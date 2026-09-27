#!/usr/bin/env perl
use strict;
use warnings;
use Gmail::Login;
use Mail::IMAPClient;
use IO::Socket::SSL qw(SSL_VERIFY_PEER);
use DBD::Pg qw(:pg_types);
use Digest::SHA qw(sha256_hex);
use Encode qw(decode FB_DEFAULT);
use Nobody::Util;
use PgDb ();                     # Your existing module, unchanged.

# Initialize NEW tables in an EXISTING database (no Gmail connection):
#   perl gmail_label_to_pg.pl --dbname mail_archive --init-db
#
# Download/resume (prompts for an app password if the environment lacks it):
#   perl gmail_label_to_pg.pl --dbname mail_archive \
#       --user you@gmail.com --label AAA_AllTrusts --verbose
#
# Alternatively use --dsn 'dbi:Pg:dbname=mail_archive;host=localhost'.
# Without --dbname/--dsn, uses PgDb's default DSN / libpq environment.
# Put PgDb.pm and its Nobody::* dependencies on PERL5LIB as usual.
# Dependencies: your PgDb module, DBI, DBD::Pg, Mail::IMAPClient,
# IO::Socket::SSL, and Term::ReadKey if using the password prompt.
#
# Storage:
#   gmail_messages: one row per (gmail_user, gm_msgid); original bytes in BYTEA.
#   gmail_mailboxes: current UIDVALIDITY and last successful index scan.
#   gmail_mailbox_uids: current label membership and UID -> Gmail-ID mapping.
#
# Every run fully rescans the selected label's METADATA, atomically replaces
# its current UID map, and downloads only bodies not already stored.
# Missing messages / removed labels NEVER delete archived message bodies.
# This is an archive plus a latest-observed membership index, not a history
# of every label change. Arrivals after SEARCH are picked up on the next run.
# The index may contain metadata-only rows until their body download succeeds.
# Bodies are committed individually, so a retry resumes after an interruption.
# Use one consistent spelling of --user for a given Gmail account.
#
# No mbox escaping, newline normalization, or inserted headers are applied to
# raw_rfc822. SHA-256 covers exactly the bytes returned by message_string().
# message_id is a convenience copy of the first Message-ID header, unfolded
# and decoded for PostgreSQL text; the authoritative bytes remain in raw_rfc822.
#
# Gmail IDs are decimal TEXT, never floating-point or signed BIGINT values.
# UIDs / UIDVALIDITY are uint32 values stored in PostgreSQL BIGINT.
#
# References:
# https://metacpan.org/pod/Mail::IMAPClient
# https://metacpan.org/pod/DBD::Pg
# https://developers.google.com/workspace/gmail/imap/imap-extensions
# https://www.rfc-editor.org/rfc/rfc5322

exit main() unless caller;

sub main {
  eex("Enter Main");
    my ($user,$pass)=Gmail::Login->load;
    my $label = 'AAA_AllTrusts';
    my ($dsn, $dbname, $init_db, $verbose, $help);
    my $batch = 200;
    GetOptions(
        'user=s' => \$user, 'label=s' => \$label,
        'dsn=s' => \$dsn, 'dbname=s' => \$dbname,
        'init-db' => \$init_db, 'batch=i' => \$batch,
        'verbose|v' => \$verbose, 'help|h' => \$help,
    ) or die "Use --help for usage\n";
    if ($help) {
        print "Usage: $0 [--dbname NAME | --dsn DSN] --init-db\n",
              "       $0 [--dbname NAME | --dsn DSN] --user EMAIL\n",
              "          [--label AAA_AllTrusts] [--batch 200] [--verbose]\n";
        return 0;
    }
    die "Unexpected arguments: @ARGV\n" if @ARGV;
    die "Choose --dbname or --dsn, not both\n"
        if defined($dbname) && defined($dsn);
    die "--batch must be positive\n" unless $batch > 0;
    if (defined $dbname) {
        die "Use --dsn for database names containing DSN punctuation\n"
            unless $dbname =~ /\A[A-Za-z0-9_.-]+\z/;
        $dsn = "dbi:Pg:dbname=$dbname";
    }
    PgDb::set_dsn($dsn) if defined $dsn;
    my $dbh = PgDb::dbh();
    die "This script requires an AutoCommit connection\n" unless $dbh->{AutoCommit};
    if ($init_db) {
        init_schema($dbh);
        print STDERR "Archive tables initialized; no Gmail connection made.\n";
        return 0;
    }
    die "--user is required (or set GMAIL_USER)\n" unless length $user;
    die "--label must not be empty\n" unless length $label;

    # Fail on missing tables before asking for a Gmail password.
    $dbh->do('SELECT gmail_user, gm_msgid, raw_rfc822 FROM gmail_messages LIMIT 0');
    $dbh->do('SELECT gmail_user, mailbox, uidvalidity FROM gmail_mailboxes LIMIT 0');
    $dbh->do('SELECT gmail_user, mailbox, uid FROM gmail_mailbox_uids LIMIT 0');

    # Serialize cooperating instances for this user, including different labels.
    # A session-level advisory lock is automatically released on disconnection.
    my $lock_key = "gmail_label_to_pg:$user";
    my ($locked) = $dbh->selectrow_array(
        'SELECT pg_try_advisory_lock(hashtextextended(?, 0))', undef, $lock_key);
    die "Another archive run holds the lock for $user\n" unless $locked;

    my ($imap, $result);
    my $ok = eval {
        my $pass = $ENV{GMAIL_APP_PASSWORD}
            // prompt_password("Gmail app password for $user: ");
        $pass =~ s/\s+//g;
        die "Empty app password\n" unless length $pass;
        $imap = Mail::IMAPClient->new(
            Server => 'imap.gmail.com', Port => 993,
            Ssl => [
                SSL_verify_mode => SSL_VERIFY_PEER,
                SSL_hostname => 'imap.gmail.com',
                SSL_verifycn_name => 'imap.gmail.com',
                SSL_verifycn_scheme => 'imap',
            ],
            User => $user, Password => $pass,
            Uid => 1, Peek => 1, Ignoresizeerrors => 1,
        ) or die "IMAP connect/login failed: $@\n";
        $result = sync_mailbox($dbh, $imap, $user, $label, $batch, $verbose);
        1;
    };
    my $error = $@;
    eval { $imap->logout } if $imap;
    my $unlocked = eval {
        $dbh->do('SELECT pg_advisory_unlock(hashtextextended(?, 0))', undef, $lock_key);
        1;
    };
    warn "Could not release advisory lock: $@" unless $unlocked;
    die $error unless $ok;
    return $result;
}

sub init_schema {
    my ($dbh) = @_;
    my @ddl = (
        q{
            CREATE TABLE IF NOT EXISTS gmail_messages (
                gmail_user TEXT NOT NULL,
                gm_msgid TEXT NOT NULL CHECK (gm_msgid ~ '^[1-9][0-9]*$'),
                gm_thrid TEXT,
                imap_internaldate TEXT,
                imap_labels TEXT,
                message_id TEXT,
                raw_rfc822 BYTEA,
                raw_sha256 TEXT,
                first_seen_at TIMESTAMPTZ NOT NULL DEFAULT now(),
                last_seen_at TIMESTAMPTZ NOT NULL DEFAULT now(),
                downloaded_at TIMESTAMPTZ,
                PRIMARY KEY (gmail_user, gm_msgid),
                CHECK (
                    (raw_rfc822 IS NULL AND raw_sha256 IS NULL AND downloaded_at IS NULL)
                    OR
                    (raw_rfc822 IS NOT NULL AND raw_sha256 IS NOT NULL
                     AND raw_sha256 ~ '^[0-9a-f]{64}$' AND downloaded_at IS NOT NULL)
                )
            )
        },
        q{
            CREATE INDEX IF NOT EXISTS gmail_messages_message_id_idx
                ON gmail_messages (message_id)
        },
        q{
            CREATE TABLE IF NOT EXISTS gmail_mailboxes (
                gmail_user TEXT NOT NULL,
                mailbox TEXT NOT NULL,
                uidvalidity BIGINT NOT NULL CHECK (uidvalidity BETWEEN 1 AND 4294967295),
                indexed_at TIMESTAMPTZ NOT NULL DEFAULT now(),
                PRIMARY KEY (gmail_user, mailbox),
                UNIQUE (gmail_user, mailbox, uidvalidity)
            )
        },
        q{
            CREATE TABLE IF NOT EXISTS gmail_mailbox_uids (
                gmail_user TEXT NOT NULL,
                mailbox TEXT NOT NULL,
                uidvalidity BIGINT NOT NULL,
                uid BIGINT NOT NULL CHECK (uid BETWEEN 1 AND 4294967295),
                gm_msgid TEXT NOT NULL,
                PRIMARY KEY (gmail_user, mailbox, uidvalidity, uid),
                UNIQUE (gmail_user, mailbox, gm_msgid),
                FOREIGN KEY (gmail_user, mailbox, uidvalidity)
                    REFERENCES gmail_mailboxes (gmail_user, mailbox, uidvalidity),
                FOREIGN KEY (gmail_user, gm_msgid)
                    REFERENCES gmail_messages (gmail_user, gm_msgid)
            )
        },
    );
    transaction($dbh, sub { $dbh->do($_) for @ddl });
}

sub rebuild_uid_index {
    my ($imap, $user, $mailbox, $batch) = @_;
    $batch //= 200;
    die "User and mailbox required\n"
        unless defined($user) && length($user) && defined($mailbox) && length($mailbox);
    die "Batch size must be a positive integer\n" unless $batch =~ /\A[1-9][0-9]*\z/;
    $imap->Uid(1);
    $imap->examine($mailbox)
        or die "EXAMINE '$mailbox' failed: " . $imap->LastError . "\n";
    my $validity = $imap->uidvalidity($mailbox);
    die "Missing or invalid UIDVALIDITY\n"
        unless defined($validity) && $validity =~ /\A[1-9][0-9]*\z/
            && $validity <= 4294967295;
    my @uids = $imap->search('ALL');
    my $search_error = $@;
    die "UID SEARCH failed: $search_error\n" if $search_error;
    my $new = {
        user => $user, mailbox => $mailbox, uidvalidity => "$validity",
        uid_to_msgid => {}, msgid_to_uid => {}, metadata => {},
    };
    while (@uids) {
        my @chunk = splice(@uids, 0, $batch);
        my $rows = $imap->fetch_hash(join(',', @chunk),
            'X-GM-MSGID', 'X-GM-THRID', 'INTERNALDATE', 'X-GM-LABELS');
        die "Metadata FETCH failed: " . $imap->LastError . "\n" unless defined $rows;
        for my $uid (@chunk) {
            my $row = $rows->{$uid};
            die "UID $uid disappeared during indexing; rerun\n" unless defined $row;
            my $id = $row->{'X-GM-MSGID'};
            die "Invalid Gmail ID for UID $uid\n"
                unless defined($id) && $id =~ /\A[1-9][0-9]*\z/;
            $id = "$id";
            die "Duplicate Gmail ID $id in mailbox\n" if exists $new->{msgid_to_uid}{$id};
            $new->{uid_to_msgid}{"$uid"} = $id;
            $new->{msgid_to_uid}{$id} = "$uid";
            $new->{metadata}{"$uid"} = $row;
        }
    }
    assert_uidvalidity($imap, $mailbox, $validity);
    return $new;
}

sub assert_uidvalidity {
    my ($imap, $mailbox, $expected) = @_;
    my $actual = $imap->uidvalidity($mailbox);
    die "UIDVALIDITY changed or could not be read; rerun to rebuild\n"
        unless defined($actual) && "$actual" eq "$expected";
}

sub replace_uid_index {
    my ($dbh, $index) = @_;
    my ($user, $mailbox, $validity) = @{$index}{qw(user mailbox uidvalidity)};
    transaction($dbh, sub {
        # These are only derived mappings. No archived message is deleted.
        $dbh->do('DELETE FROM gmail_mailbox_uids WHERE gmail_user=? AND mailbox=?',
            undef, $user, $mailbox);
        $dbh->do(q{
            INSERT INTO gmail_mailboxes (gmail_user, mailbox, uidvalidity)
            VALUES (?, ?, ?)
            ON CONFLICT (gmail_user, mailbox) DO UPDATE
            SET uidvalidity=EXCLUDED.uidvalidity, indexed_at=now()
        }, undef, $user, $mailbox, $validity);
        my $message = $dbh->prepare(q{
            INSERT INTO gmail_messages
                (gmail_user, gm_msgid, gm_thrid, imap_internaldate, imap_labels)
            VALUES (?, ?, ?, ?, ?)
            ON CONFLICT (gmail_user, gm_msgid) DO UPDATE SET
                gm_thrid=EXCLUDED.gm_thrid,
                imap_internaldate=EXCLUDED.imap_internaldate,
                imap_labels=EXCLUDED.imap_labels,
                last_seen_at=now()
        });
        my $mapping = $dbh->prepare(q{
            INSERT INTO gmail_mailbox_uids
                (gmail_user, mailbox, uidvalidity, uid, gm_msgid)
            VALUES (?, ?, ?, ?, ?)
        });
        for my $uid (sort { $a <=> $b } keys %{ $index->{uid_to_msgid} }) {
            my $id = $index->{uid_to_msgid}{$uid};
            my $row = $index->{metadata}{$uid};
            $message->execute($user, $id,
                map { pg_text($row->{$_}) } qw(X-GM-THRID INTERNALDATE X-GM-LABELS));
            $mapping->execute($user, $mailbox, $validity, $uid, $id);
        }
    });
}

sub sync_mailbox {
    my ($dbh, $imap, $user, $mailbox, $batch, $verbose) = @_;
    my $index = rebuild_uid_index($imap, $user, $mailbox, $batch);
    my ($old) = $dbh->selectrow_array(
        'SELECT uidvalidity FROM gmail_mailboxes WHERE gmail_user=? AND mailbox=?',
        undef, $user, $mailbox);
    warn "UIDVALIDITY changed ($old -> $index->{uidvalidity}); replacing UID mappings\n"
        if defined($old) && "$old" ne $index->{uidvalidity};
    replace_uid_index($dbh, $index);

    # NULL body means incomplete. Do not use highest UID as a download watermark.
    my $pending = $dbh->selectall_arrayref(q{
        SELECT u.uid::text AS uid, u.gm_msgid
        FROM gmail_mailbox_uids u
        JOIN gmail_messages m USING (gmail_user, gm_msgid)
        WHERE u.gmail_user=? AND u.mailbox=? AND u.uidvalidity=?
          AND m.raw_rfc822 IS NULL
        ORDER BY u.uid
    }, { Slice => {} }, $user, $mailbox, $index->{uidvalidity});
    my $total = scalar keys %{ $index->{uid_to_msgid} };
    printf STDERR "%d indexed; %d need bodies; %d already stored\n",
        $total, scalar(@$pending), $total - scalar(@$pending);

    # Use DBI prepared statements from PgDb::dbh rather than PgDb::insert/copy_bulk:
    # explicit PG_BYTEA binding preserves tabs, NULs, backslashes and newlines.
    my $save = $dbh->prepare(q{
        UPDATE gmail_messages SET raw_rfc822=?, raw_sha256=?, message_id=?,
            downloaded_at=now()
        WHERE gmail_user=? AND gm_msgid=? AND raw_rfc822 IS NULL
    });
    my ($done, $failed) = (0, 0);
    while (@$pending) {
        my @chunk = splice(@$pending, 0, $batch);
        assert_uidvalidity($imap, $mailbox, $index->{uidvalidity});
        for my $row (@chunk) {
            my ($uid, $id) = @{$row}{qw(uid gm_msgid)};
            # Read-only selection + PEEK; original byte string is never rewritten.
            my $raw = $imap->message_string($uid);
            unless (defined $raw) {
                warn "UID $uid fetch failed: " . $imap->LastError . "\n";
                $failed++;
                next;
            }
            die "IMAP returned a character string rather than bytes for UID $uid\n"
                if utf8::is_utf8($raw);
            $save->bind_param(1, $raw, { pg_type => PG_BYTEA });
            $save->bind_param(2, sha256_hex($raw));
            $save->bind_param(3, message_id_header($raw));
            $save->bind_param(4, $user);
            $save->bind_param(5, $id);
            $save->execute();       # AutoCommit: body, hash, timestamp together.
            $done++;
            printf STDERR "\r%d bodies stored", $done if $verbose || $done % 50 == 0;
        }
    }
    printf STDERR "\nDone: %d bodies stored, %d failed\n", $done, $failed;
    return $failed ? 1 : 0;
}

sub message_id_header {
    my ($raw) = @_;
    my ($headers) = split /\r?\n\r?\n/, $raw, 2;
    $headers =~ s/\r?\n[ \t]+/ /g;
    return undef unless $headers =~ /^Message-ID:[ \t]*([^\r\n]*)/mi;
    my $id = $1;
    $id =~ s/[ \t]+\z//;
    return pg_text($id);
}

sub pg_text {
    my ($value) = @_;
    return undef unless defined $value;
    # Only auxiliary metadata is decoded; raw RFC message bytes are untouched.
    $value = decode('UTF-8', $value, FB_DEFAULT) unless utf8::is_utf8($value);
    $value =~ s/\x00/\x{FFFD}/g;  # PostgreSQL TEXT cannot contain NUL.
    return $value;
}

sub transaction {
    my ($dbh, $code) = @_;
    die "Nested transaction not supported\n" unless $dbh->{AutoCommit};
    $dbh->begin_work;
    my $ok = eval { $code->(); $dbh->commit; 1 };
    my $error = $@;
    unless ($ok) {
        eval { $dbh->rollback };
        die $error;
    }
}

sub prompt_password {
    my ($prompt) = @_;
    eval { require Term::ReadKey; 1 }
        or die "Install Term::ReadKey or set GMAIL_APP_PASSWORD\n";
    die "Password prompt requires a terminal; set GMAIL_APP_PASSWORD\n" unless -t STDIN;
    print STDERR $prompt;
    local $SIG{INT} = sub { Term::ReadKey::ReadMode('restore'); die "\nInterrupted\n" };
    Term::ReadKey::ReadMode('noecho');
    chomp(my $pass = <STDIN> // '');
    Term::ReadKey::ReadMode('restore');
    print STDERR "\n";
    return $pass;
}

1;
