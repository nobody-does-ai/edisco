package Msg::RawStore;
use common::sense;
use Exporter qw(import);
use PgDb;
use Nobody::JSON qw(json jsonl);
use XML::LibXML ();
use Digest::MD5 qw(md5_hex);

our @EXPORT_OK = qw(
  ensure_raw_tables
  ensure_cooked_tables
  save_gmail_raw
  save_cooked
  cook_jsonl_line
  cook_xmll_line
  save_jsonl_line
  save_xmll
  save_xmll_line
  save_xmll_document
  save_xmll_file
  xmll_strings_from_document
  xmll_strings_from_file
  uid_known
  remember_uid
);

sub ensure_raw_tables {
  state $done;
  return if $done;

  my $dbh = PgDb->dbh;
  $dbh->do(q{
    create or replace function raw_ignore_md5_collision()
    returns trigger
    language plpgsql
    as $$
    declare
      col name := TG_ARGV[0];
      val text;
      hit integer;
    begin
      val := to_jsonb(NEW) ->> col::text;
      perform pg_advisory_xact_lock(
        hashtext(TG_TABLE_SCHEMA || '.' || TG_TABLE_NAME),
        hashtext(md5(val))
      );

      execute format(
        'select 1 from %I.%I where md5(%I) = md5($1) limit 1',
        TG_TABLE_SCHEMA,
        TG_TABLE_NAME,
        col
      )
      into hit
      using val;

      if hit is not null then
        return null;
      end if;

      return NEW;
    end
    $$;
  });
  $dbh->do(q{
    create table jsonl (
      jsonl text not null
    )
  }) unless _relation_exists('jsonl');
  $dbh->do(q{
    create unique index jsonl_md5_idx
      on jsonl (md5(jsonl))
  }) unless _relation_exists('jsonl_md5_idx');
  $dbh->do(q{
    create table xmll (
      xmll text not null
    )
  }) unless _relation_exists('xmll');
  $dbh->do(q{
    create unique index xmll_md5_idx
      on xmll (md5(xmll))
  }) unless _relation_exists('xmll_md5_idx');
  _ensure_ignore_trigger(jsonl => 'jsonl');
  _ensure_ignore_trigger(xmll => 'xmll');

  $done = 1;
  return 1;
}

sub _ensure_ignore_trigger {
  die "_ensure_ignore_trigger(table, column)" unless @_ == 2;
  my ($table, $column) = @_;
  my $dbh = PgDb->dbh;
  my $trigger = "${table}_ignore_md5_collision";

  $dbh->do("drop trigger if exists $trigger on $table");
  $dbh->do(qq{
    create trigger $trigger
      before insert on $table
      for each row
      execute function raw_ignore_md5_collision('$column')
  });
}

sub _relation_exists {
  die "_relation_exists(name)" unless @_ == 1;
  my ($name) = @_;
  return defined PgDb->dbh->selectrow_array('select to_regclass(?)', undef, $name);
}

sub save_gmail_raw {
  die "save_gmail_raw(raw)" unless @_ == 1;
  my ($raw) = @_;
  return save_jsonl_line(jsonl->encode([$raw]));
}

sub save_jsonl_line {
  die "save_jsonl_line(jsonl)" unless @_ == 1;
  my ($line) = @_;
  return _insert_text(jsonl => jsonl => $line);
}

sub save_xmll {
  die "save_xmll(xmll)" unless @_ == 1;
  my ($record) = @_;
  return save_xmll_line(jsonl->encode([$record]));
}

sub save_xmll_line {
  die "save_xmll_line(xmll)" unless @_ == 1;
  my ($line) = @_;
  return _insert_text(xmll => xmll => $line);
}

sub save_xmll_file {
  die "save_xmll_file(path)" unless @_ == 1;
  my ($file) = @_;
  my $parser = XML::LibXML->new(huge => 1);
  return save_xmll_document($parser->parse_file($file));
}

sub save_xmll_document {
  die "save_xmll_document(doc)" unless @_ == 1;
  my ($doc) = @_;
  my $saved = 0;
  $saved += save_xmll($_) for xmll_strings_from_document($doc);
  return $saved;
}

sub xmll_strings_from_file {
  die "xmll_strings_from_file(path)" unless @_ == 1;
  my ($file) = @_;
  my $parser = XML::LibXML->new(huge => 1);
  return xmll_strings_from_document($parser->parse_file($file));
}

sub xmll_strings_from_document {
  die "xmll_strings_from_document(doc)" unless @_ == 1;
  my ($doc) = @_;
  my $root = $doc->documentElement // die "XML document has no root element";
  return map { $_->toString(0) }
    grep { $_->nodeType == XML::LibXML::XML_ELEMENT_NODE() }
    $root->childNodes;
}

sub ensure_cooked_tables {
  state $done;
  return if $done;
  my $dbh = PgDb->dbh;
  $dbh->do(q{
    CREATE TABLE IF NOT EXISTS header (
      md5    text NOT NULL,
      source text NOT NULL,
      name   text NOT NULL,
      value  text NOT NULL
    )
  });
  $dbh->do(q{
    CREATE INDEX IF NOT EXISTS header_md5_idx ON header (md5)
  });
  $dbh->do(q{
    CREATE TABLE IF NOT EXISTS body (
      md5    text NOT NULL,
      source text NOT NULL,
      seq    int  NOT NULL,
      line   text NOT NULL,
      PRIMARY KEY (md5, seq)
    )
  });
  $done = 1;
}

sub _already_cooked {
  my ($md5) = @_;
  return defined PgDb->dbh->selectrow_array(
    'SELECT 1 FROM header WHERE md5=? LIMIT 1', undef, $md5
  );
}

sub save_cooked {
  die "save_cooked(msg)" unless @_ == 1;
  my ($msg) = @_;
  ensure_cooked_tables();
  my $md5 = $msg->md5;
  return 0 if _already_cooked($md5);

  my $dbh   = PgDb->dbh;
  my $sth_h = $dbh->prepare('INSERT INTO header (md5, source, name, value) VALUES (?,?,?,?)');
  $sth_h->execute($md5, 'eml', $_->[0], $_->[1]) for @{ $msg->all_headers };

  my $lines = $msg->body_lines;
  my $sth_b = $dbh->prepare(
    'INSERT INTO body (md5, source, seq, line) VALUES (?,?,?,?) ON CONFLICT DO NOTHING'
  );
  $sth_b->execute($md5, 'eml', $_, $lines->[$_]) for 0 .. $#$lines;

  return 1;
}

sub cook_jsonl_line {
  die "cook_jsonl_line(line)" unless @_ == 1;
  my ($line) = @_;
  my $arr = eval { json->decode($line) };
  return 0 unless ref($arr) eq 'ARRAY' && defined $arr->[0];
  require Msg::Msg;
  return save_cooked( Msg::Msg->new($arr->[0]) );
}

sub cook_xmll_line {
  die "cook_xmll_line(line)" unless @_ == 1;
  my ($line) = @_;
  my $arr = eval { json->decode($line) };
  return 0 unless ref($arr) eq 'ARRAY' && defined $arr->[0];
  my $xml_str = $arr->[0];

  my $doc = eval { XML::LibXML->new->parse_string($xml_str) };
  return 0 unless $doc;
  my $el     = $doc->documentElement;
  my $source = lc($el->nodeName);   # sms, mms, call
  my $md5    = md5_hex($xml_str);

  ensure_cooked_tables();
  return 0 if _already_cooked($md5);

  my %attr = map { lc($_->nodeName) => $_->getValue } $el->attributes;

  my $body_text = '';
  if ($source eq 'sms') {
    $body_text = delete($attr{body}) // '';
  } elsif ($source eq 'mms') {
    for my $part ($el->findnodes('.//part')) {
      my %pa = map { lc($_->nodeName) => $_->getValue } $part->attributes;
      next unless ($pa{ct} // '') eq 'text/plain';
      $body_text .= $pa{text} // '';
    }
    for my $addr ($el->findnodes('.//addr')) {
      my %aa = map { lc($_->nodeName) => $_->getValue } $addr->attributes;
      my $type    = $aa{type}    // next;
      my $address = $aa{address} // next;
      $attr{from} = $address if $type == 137;
      $attr{to}   = $address if $type == 151;
    }
  }

  # Millisecond → second timestamps
  for my $k (qw(date date_sent)) {
    $attr{$k} = int($attr{$k} / 1000)
      if defined $attr{$k} && $attr{$k} =~ /\A\d+\z/ && $attr{$k} > 9_999_999_999;
  }

  # Drop null-string values
  my @pairs = grep { defined $_->[1] && $_->[1] ne 'null' }
              map  { [ $_, $attr{$_} ] } sort keys %attr;

  my $dbh   = PgDb->dbh;
  my $sth_h = $dbh->prepare('INSERT INTO header (md5, source, name, value) VALUES (?,?,?,?)');
  $sth_h->execute($md5, $source, $_->[0], $_->[1]) for @pairs;

  my @lines = split /\n/, $body_text, -1;
  my $sth_b = $dbh->prepare(
    'INSERT INTO body (md5, source, seq, line) VALUES (?,?,?,?) ON CONFLICT DO NOTHING'
  );
  $sth_b->execute($md5, $source, $_, $lines[$_]) for 0 .. $#lines;

  return 1;
}

sub _ensure_imap_uid_table {
  state $done;
  return if $done;
  PgDb->dbh->do(q{
    CREATE TABLE IF NOT EXISTS imap_uid (
      account     text   NOT NULL,
      folder      text   NOT NULL,
      uidvalidity bigint NOT NULL,
      uid         bigint NOT NULL,
      md5         text,
      message_id  text,
      PRIMARY KEY (account, folder, uidvalidity, uid)
    )
  });
  $done = 1;
}

sub uid_known {
  die "uid_known(account, folder, uidvalidity, uid)" unless @_ == 4;
  my ($account, $folder, $uidvalidity, $uid) = @_;
  _ensure_imap_uid_table();
  return defined PgDb->dbh->selectrow_array(
    'SELECT 1 FROM imap_uid WHERE account=? AND folder=? AND uidvalidity=? AND uid=?',
    undef, $account, $folder, $uidvalidity, $uid
  );
}

sub remember_uid {
  die "remember_uid(account, folder, uidvalidity, uid, md5, message_id)" unless @_ == 6;
  my ($account, $folder, $uidvalidity, $uid, $md5, $message_id) = @_;
  _ensure_imap_uid_table();
  PgDb->dbh->do(
    'INSERT INTO imap_uid (account, folder, uidvalidity, uid, md5, message_id)
     VALUES (?,?,?,?,?,?) ON CONFLICT DO NOTHING',
    undef, $account, $folder, $uidvalidity, $uid, $md5, $message_id
  );
}

sub _insert_text {
  die "_insert_text(table, column, text)" unless @_ == 3;
  my ($table, $column, $text) = @_;
  die "$column text required" unless defined $text;

  ensure_raw_tables();

  state %sth;
  my $key = "$table.$column";
  $sth{$key} //= PgDb->dbh->prepare(
    "insert into $table ($column) values (?)"
  );
  $sth{$key}->execute($text);
  return 0 + $sth{$key}->rows;
}

1;
