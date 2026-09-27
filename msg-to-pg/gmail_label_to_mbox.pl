#!/usr/bin/env perl
#
# gmail_label_to_mbox.pl - download every message carrying a Gmail label
#                          and write them to a single mbox (mboxrd) file.
#
# Usage:
#   GMAIL_APP_PASSWORD=xxxxxxxxxxxxxxxx \
#     ./gmail_label_to_mbox.pl --user you@gmail.com \
#                              [--label AAA_AllTrusts] [--out AAA_AllTrusts.mbox]
#                              [--no-gm-headers] [--verbose]
#
# Authentication: Gmail IMAP with an App Password
#   (Google Account -> Security -> 2-Step Verification -> App passwords).
#   The password is read from $GMAIL_APP_PASSWORD, or prompted for (no echo).
#
# The mailbox is opened with EXAMINE (read-only) and bodies are fetched with
# BODY.PEEK[], so nothing on the server is modified -- no \Seen flags change.
#
# Output format is mboxrd: each message is preceded by a "From " line built
# from the envelope sender and the IMAP INTERNALDATE, and any body line that
# matches /^>*From / gets one extra ">" so the file round-trips losslessly.
#
# By default, Gmail metadata and custom provenance headers are prepended:
#   X-GM-MSGID, X-GM-THRID, X-Gmail-Labels, X-IMAP-UID,
#   X-IMAP-UIDVALIDITY, X-IMAP-Mailbox, X-IMAP-User
# --no-gm-headers omits these additions. Output still normalizes CRLF to LF,
# applies mboxrd escaping, and adds mbox separators; it is NOT byte-for-byte raw.
#
# This is still a full export, not an incremental downloader:
#   * Rebuilds an in-memory UID <-> X-GM-MSGID index on every run.
#   * Downloads the messages enumerated by that rebuild.
#   * OVERWRITES --out, including with an empty file for an empty label.
#   * Does not persist the index or track which messages were downloaded.
#   * A failed export can leave a partial output file; check the exit status.
#
# Integration points are marked INDEX below. The rebuild function returns a
# fresh structure only on success. A separate set of downloaded Gmail IDs is
# needed for resume/deduplication; index membership alone does not prove download.
#
# API references:
# https://metacpan.org/pod/Mail::IMAPClient
# https://developers.google.com/workspace/gmail/imap/imap-extensions
# https://datatracker.ietf.org/doc/html/rfc9051
#
# Requires: Mail::IMAPClient, IO::Socket::SSL   (cpan Mail::IMAPClient IO::Socket::SSL)
#           Term::ReadKey is required only for the hidden password prompt.

use strict;
use warnings;
use Getopt::Long;
use Mail::IMAPClient;
use IO::Socket::SSL;
use Time::Local qw(timegm);
use POSIX qw(strftime);
BEGIN {
  package Nobody::JSON;
  use Nobody::Util qw(safe_can);
};
use Nobody::JSON;
use Nobody::Util;
use Gmail::Login;

die "extra args" if @ARGV;
my $label      = 'AAA_AllTrust';
my $out        = '';
my $gm_headers = 1;
my $verbose    = 0;
my $batch      = 200;


die "Specify --user you\@gmail.com (or set GMAIL_USER)\n" unless $user;
die "--batch must be positive\n" unless $batch > 0;
die "User and label must not contain line breaks\n" if "$user$label" =~ /[\r\n]/;
($out = "$label.mbox") =~ s{[/\\ ]}{_}g unless length $out;

# ---------------------------------------------------------------- connect
my $imap = Mail::IMAPClient->new(
    Server   => 'imap.gmail.com',
    Port     => 993,
    Ssl      => [ SSL_verify_mode => SSL_VERIFY_PEER ],
    User     => $user,
    Password => $pass,
    Uid      => 1,
    Peek     => 1,          # BODY.PEEK[] -- don't set \Seen
    Ignoresizeerrors => 1,  # Gmail sizes are occasionally off by a few bytes
) or die "IMAP connect/login failed: $@\n";

# Gmail exposes labels as IMAP folders; nested labels use "/" (e.g. "Parent/Child").
unless ($imap->exists($label)) {
    my @folders = grep { !/^\[Gmail\]/ } @{ $imap->folders || [] };
    die "Label '$label' not found. Available labels:\n  "
      . join("\n  ", sort @folders) . "\n";
}

$imap->examine($label) or die "EXAMINE '$label' failed: " . $imap->LastError . "\n";

# INDEX: This full-export script deliberately rebuilds every time.
# With persisted state, compare user, mailbox, AND UIDVALIDITY before reusing
# any UID mappings. Never reuse old UIDs just because the username matches.
my $index = rebuild_uid_index($imap, $user, $label, $batch);
my @uids = sort { $a <=> $b } keys %{ $index->{uid_to_msgid} };
printf STDERR "%d messages in '%s'\n", scalar @uids, $label;
printf STDERR "UIDVALIDITY: %s\n", $index->{uidvalidity} if $verbose;

# ---------------------------------------------------------------- output
open my $fh, '>:raw', $out or die "Cannot write $out: $!\n";

my ($done, $failed) = (0, 0);
while (my @chunk = splice @uids, 0, $batch) {

    # Metadata for the whole batch in one round trip.
    my $meta = $imap->fetch_hash(\@chunk,
        'INTERNALDATE', 'RFC822.SIZE', 'X-GM-MSGID', 'X-GM-THRID', 'X-GM-LABELS')
      or die "FETCH metadata failed: " . $imap->LastError . "\n";

    for my $uid (@chunk) {
        my $msg = $imap->message_string($uid);
        unless (defined $msg) {
            warn "UID $uid: fetch failed: " . $imap->LastError . "\n";
            $failed++;
            next;
        }
        use Digest::MD5 qw(md5_hex);
        my($md5)=md5_hex($msg);
        my $m = $meta->{$uid} || {};

        $msg =~ s/\r\n/\n/g;             # mbox is LF-terminated
        $msg .= "\n" unless $msg =~ /\n\z/;

        if ($gm_headers) {
            my $labels = $m->{'X-GM-LABELS'} // '';
            $labels =~ s/^\(|\)$//g;
            my $prov = '';
            $prov .= "X-GM-MSGID: $m->{'X-GM-MSGID'}\n" if defined $m->{'X-GM-MSGID'};
            $prov .= "X-GM-THRID: $m->{'X-GM-THRID'}\n" if defined $m->{'X-GM-THRID'};
            $prov .= "X-Gmail-Labels: " . gm_labels($labels) . "\n" if length $labels;
            $prov .= "X-IMAP-UID: $uid\n";
            $prov .= "X-IMAP-UIDVALIDITY: $index->{uidvalidity}\n";
            $prov .= "X-IMAP-Mailbox: $index->{mailbox}\n";
            $prov .= "X-IMAP-User: $index->{user}\n";
            $msg = $prov . $msg;
        }

        $msg =~ s/^(>*From )/>$1/mg;     # mboxrd escaping

        print {$fh} "From ", envelope_sender($msg), " ",
                    asctime_from_internaldate($m->{INTERNALDATE}), "\n",
                    $msg, "\n"
          or die "Write to $out failed: $!\n";

        $done++;
        printf STDERR "\r%d written", $done if $verbose || $done % 50 == 0;
    }
}

close $fh or die "Close $out failed: $!\n";
$imap->logout;
printf STDERR "\nDone: %d messages written to %s%s\n",
    $done, $out, $failed ? " ($failed failed)" : '';
return $failed ? 1 : 0;

# ---------------------------------------------------------------- helpers

# INDEX: Rebuild the selected mailbox's UID <-> Gmail message-ID mappings.
# Fetches metadata only. Leaves the connection in UID mode, selected read-only.
# If this dies, an existing index held by the caller remains untouched.
# The returned index covers SEARCH's result, not arrivals after that SEARCH.
sub rebuild_uid_index {
    my ($imap, $user, $mailbox, $batch_size) = @_;
    $batch_size //= 200;

    die "User and mailbox are required\n"
        unless defined($user) && length($user)
            && defined($mailbox) && length($mailbox);
    die "Batch size must be a positive integer\n"
        unless $batch_size =~ /\A[1-9][0-9]*\z/;

    $imap->Uid(1);
    $imap->examine($mailbox)
        or die "EXAMINE '$mailbox' failed: " . $imap->LastError . "\n";

    my $validity = $imap->uidvalidity($mailbox);
    die "Cannot obtain UIDVALIDITY for '$mailbox'\n"
        unless defined($validity) && $validity =~ /\A[1-9][0-9]*\z/;

    my @uids = $imap->search('ALL');
    my $search_error = $@;
    die "UID SEARCH failed: $search_error\n" if $search_error;

    my $new = {
        user          => $user,
        mailbox       => $mailbox,
        uidvalidity   => "$validity",
        uid_to_msgid  => {},
        msgid_to_uid  => {},
    };

    while (@uids) {
        my @batch = splice(@uids, 0, $batch_size);
        my $metadata = $imap->fetch_hash(join(',', @batch), 'X-GM-MSGID');
        die "UID FETCH failed: " . $imap->LastError . "\n"
            unless defined $metadata;

        for my $uid (@batch) {
            my $row = $metadata->{$uid};
            die "UID $uid disappeared during rebuild; retry the rebuild\n"
                unless defined $row;

            my $msgid = $row->{'X-GM-MSGID'};
            die "Missing or invalid X-GM-MSGID for UID $uid\n"
                unless defined($msgid) && $msgid =~ /\A[1-9][0-9]*\z/;

            # Treat Gmail's unsigned 64-bit ID as a string, not a float.
            $msgid = "$msgid";
            die "Duplicate X-GM-MSGID $msgid in '$mailbox'\n"
                if exists $new->{msgid_to_uid}{$msgid};

            $new->{uid_to_msgid}{"$uid"} = $msgid;
            $new->{msgid_to_uid}{$msgid} = "$uid";
        }
    }

    return $new;
}

# Envelope sender for the "From " line: Return-Path, else From:, else MAILER-DAEMON.
sub envelope_sender {
    my ($msg) = @_;
    my ($hdr) = split /\n\n/, $msg, 2;
    $hdr =~ s/\n[ \t]+/ /g;              # unfold
    for my $field ('Return-Path', 'From') {
        if ($hdr =~ /^\Q$field\E:\s*(.*)$/mi) {
            my $v = $1;
            return $1 if $v =~ /<([^<>\s]+\@[^<>\s]+)>/;
            return $1 if $v =~ /([^\s<>"]+\@[^\s<>"]+)/;
        }
    }
    return 'MAILER-DAEMON';
}

# IMAP INTERNALDATE ("17-Jul-2026 02:44:25 -0700") -> asctime in UTC.
sub asctime_from_internaldate {
    my ($d) = @_;
    my %mon; @mon{qw(Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec)} = (0 .. 11);
    if (defined $d
        && $d =~ /(\d{1,2})-(\w{3})-(\d{4}) (\d\d):(\d\d):(\d\d) ([+-])(\d\d)(\d\d)/
        && exists $mon{$2}) {
        my $t = timegm($6, $5, $4, $1, $mon{$2}, $3);
        $t -= ($7 eq '-' ? -1 : 1) * ($8 * 3600 + $9 * 60);
        return strftime('%a %b %e %H:%M:%S %Y', gmtime $t);
    }
    return strftime('%a %b %e %H:%M:%S %Y', gmtime);
}

# Turn IMAP label list ('"\\Important" AAA_AllTrusts "Foo Bar"') into
# Takeout style ('Important,AAA_AllTrusts,Foo Bar').
sub gm_labels {
  my ($s) = @_;
  my @l;
  while ($s =~ /\G\s*(?:"((?:[^"\\]|\\.)*)"|(\S+))/g) {
    my $x = defined $1 ? $1 : $2;
    $x =~ s/\\(.)/$1/g;
    $x =~ s/^\\//;
    push @l, $x;
  }
  return join ',', @l;
}
