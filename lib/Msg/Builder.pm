package Msg::Builder;
use common::sense;
use Nobody::Util;
use Digest::MD5 qw(md5_hex);
use Email::MIME;
use MIME::Base64 qw(decode_base64);
use POSIX qw(strftime);
<<<<<<< HEAD
use Msg::Msg ();
||||||| parent of 6be1373 (x)
use Msg ();
=======
use LWP::MediaTypes qw(media_suffix);
use File::MMagic;
use Msg ();
>>>>>>> 6be1373 (x)

require Exporter;
our @ISA = qw(Exporter);
our @EXPORT_OK = qw(emit_email save_attachment_bytes process_parts);

# Build a cooked Msg from a raw MIME email: extract text, save binary parts.
sub from_mime {
    my ($class, $raw, $inc) = @_;
    $inc->mkpath unless -d $inc or !defined $inc;
    confess("raw not defined") unless defined $raw;
    my $email = Email::MIME->new(Msg::Msg::as_octets($raw));
    my $body  = '';
    my @att_files;

    $email->walk_parts(sub {
        my $part = shift;
        return if $part->subparts;

        my $ct = lc($part->content_type // '');
        $ct =~ s/;.*//; $ct =~ s/\s+//g;

        my $disposition = $part->header('Content-Disposition') // '';

        if ($ct eq 'text/plain' && $disposition !~ /attachment/i) {
            my $text = eval { $part->body_str } // $part->body;
            $body .= ($body eq '' ? '' : "\n\n") . $text;
        } else {
            my $fn = save_attachment_bytes($inc, $ct, $part->body);
            push @att_files, $fn if defined $fn;
        }
    });

    my $hdrs = $email->header_obj->as_string;
    $hdrs =~ s/\r?\n\z//;
    $hdrs .= "\nX-Attachment: $_" for @att_files;

    return Msg::Msg->new(join("\n", $hdrs, "", $body));
}

# Build a Msg from a cleaned SMS data hash.
# opts: domain, me (hashref of me-numbers => true)
sub from_sms {
    my ($class, $sms, %opts) = @_;
    my $domain = $opts{domain} // 'sms.org';
    my $is_me  = $opts{me}     // {};

    my @others = grep { !$is_me->{$_} } @{$sms->{address} // []};
    return undef unless @others;

    my $norm    = $others[0];
    my $date    = $sms->{date}         // 0;
    my $type    = $sms->{type}         // 0;
    my $body    = $sms->{body}         // '';
    my $contact = $sms->{contact_name} // '';
    $contact    = '' if $contact eq '(Unknown)';

    my ($from, $to);
    if ($type == 1) {
        $from = $norm;
        $to   = me_addr($is_me, $domain);
    } else {
        $from = me_addr($is_me, $domain);
        $to   = $norm;
    }

    return Msg::Msg->new(emit_email(
        from    => $from,
        to      => $to,
        date    => epoch_to_rfc2822($date),
        mid     => sprintf("<%s.sms\@%s>", $date, $domain),
        subject => ($type == 1 ? "SMS from " : "SMS to ") . ($contact || $norm),
        body    => $body,
        xhdrs   => [
            "X-SMS-Address: $norm",
            "X-SMS-Type: $type",
            "X-SMS-Date: $date",
        ],
    ));
}

# Build a Msg from a cleaned MMS data hash.
# data must already have body/attachments extracted (via process_parts).
# opts: domain, me (hashref of me-numbers => true)
sub from_mms {
    my ($class, $mms, %opts) = @_;
    my $domain = $opts{domain} // 'sms.org';
    my $is_me  = $opts{me}     // {};

    my @others = grep { !$is_me->{$_} } @{$mms->{address} // []};
    return undef unless @others;

    my $date      = $mms->{date}         // 0;
    my $msg_box   = $mms->{msg_box}      // 0;
    my $contact   = $mms->{contact_name} // '';
    $contact      = '' if $contact eq '(Unknown)';
    my $body      = $mms->{body}         // '';
    my @att_files = @{$mms->{attachments} // []};

    return undef if $body eq '' && !@att_files;

    my $primary = $others[0];
    my $label   = $contact ne '' ? $contact : $primary;

    my ($from, $to, $cc);
    if ($msg_box == 2) {
        $from = me_addr($is_me, $domain);
        $to   = $primary;
    } else {
        $from = $primary;
        $to   = me_addr($is_me, $domain);
    }
    $cc = join(', ', @others[1..$#others]) if @others > 1;

    return Msg::Msg->new(emit_email(
        from    => $from,
        to      => $to,
        (defined $cc ? (cc => $cc) : ()),
        date    => epoch_to_rfc2822($date),
        mid     => sprintf("<%s.mms\@%s>", $date, $domain),
        subject => ($msg_box == 2 ? "MMS to " : "MMS from ") . $label,
        body    => $body,
        xhdrs   => [
            "X-MMS-Msg-Box: $msg_box",
            "X-MMS-Date: $date",
            "X-MMS-Type: " . ($mms->{m_type} // ''),
            (map { "X-Attachment: $_" } @att_files),
        ],
    ));
}

# Extract body text and save binary attachments from an XML-parsed MMS parts
# structure (array of part-group hashes from XMLin).  Returns ($body, \@filenames).
sub process_parts {
    my ($parts, $inc) = @_;
    my $body = '';
    my @att;
    for my $pg (@{$parts // []}) {
        next unless ref $pg eq 'HASH';
        for my $part (@{ref $pg->{part} eq 'ARRAY' ? $pg->{part} : []}) {
            next unless ref $part eq 'HASH';
            my $ct   = $part->{ct}   // '';
            my $text = $part->{text} // '';
            my $data = $part->{data} // '';
            if    ($ct eq 'text/plain' && $text ne '')  { $body .= ($body eq '' ? '' : "\n\n") . $text }
            elsif ($ct =~ m{application/smil}i)          { }
            elsif ($ct =~ m{text/}i      && $text ne '')  { $body .= ($body eq '' ? '' : "\n\n") . $text }
            elsif ($data ne '') {
                my $fn = save_attachment_bytes($inc, $ct, decode_base64($data));
                push @att, $fn if defined $fn;
            }
        }
    }
    return ($body, \@att);
}

sub save_attachment_bytes {
    my ($inc, $ct, $bytes) = @_;
    return undef unless defined $bytes && length($bytes);
    my $md5 = md5_hex($bytes);
    my $ext = media_suffix($ct);
    my $fn  = "${md5}.${ext}";
    my $dst = $inc->child($fn);
    $dst->spew_raw($bytes) unless $dst->exists;
    return $fn;
}

sub emit_email {
    my (%a) = @_;
    my @hdr;
    push @hdr, "From: $a{from}"       if defined $a{from};
    push @hdr, "To: $a{to}"           if defined $a{to};
    push @hdr, "CC: $a{cc}"           if defined $a{cc};
    push @hdr, "Date: $a{date}"       if defined $a{date};
    push @hdr, "Message-ID: $a{mid}"  if defined $a{mid};
    push @hdr, "Subject: $a{subject}" if defined $a{subject};
    push @hdr, @{ $a{xhdrs} // [] };
    return join("\n", @hdr, '', $a{body} // '');
}

sub me_addr {
    my ($is_me, $domain) = @_;
    my $num = (sort keys %$is_me)[0];
    return qq{"me" <$num\@$domain>};
}

sub epoch_to_rfc2822 {
    my ($epoch) = @_;
    return strftime("%a, %d %b %Y %H:%M:%S +0000", gmtime($epoch || 0));
}

1;
