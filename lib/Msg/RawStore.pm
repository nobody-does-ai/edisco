package Msg::RawStore;
use common::sense;
use Nobody::Util;
use Exporter qw(import);
#    use PgDb;
use Nobody::JSON qw(json jsonl);
use XML::LibXML ();
use Digest::MD5 qw(md5_hex);
our($DB)=0;
our @EXPORT_OK = qw(
  uid_known
  remember_uid
  ensure_raw_tables
  ensure_cooked_tables
  save_gmail_raw
  save_cooked
  cook_jsonl_line
  cook_xmll_line
  save_jsonl_line
  xmll_strings_from_document
  xmll_strings_from_file
  save_xmll
  save_xmll_line
  save_xmll_document
  save_xmll_file
);

sub ensure_raw_tables {
  state $done;
  return 1 if $done++;
  return 1;
}

sub save_gmail_raw {
  die "save_gmail_raw(raw)" unless @_ == 1;
  my ($raw) = @_;
  my $md5 = _raw_md5($raw);
  my $saved = _insert_jsonl_line($md5, jsonl->encode([$raw]));
  _remember_raw_message_id($md5, $raw);
  return $saved;
}

sub save_jsonl_line {
  die "save_jsonl_line(jsonl)" unless @_ == 1;
  my ($line) = @_;
  my ($md5, $raw) = _jsonl_identity($line);
  my $saved = _insert_jsonl_line($md5, $line);
  _remember_raw_message_id($md5, $raw) if defined $raw;
  return $saved;
}

sub _insert_jsonl_line {
  return unless $DB;
  die "_insert_jsonl_line(md5, jsonl)" unless @_ == 2;
  my ($md5, $line) = @_;
  die "md5 required" unless defined($md5) && length($md5);
  die "jsonl text required" unless defined $line;

  state $sth = PgDb->dbh->prepare(
    "insert into jsonl (md5, jsonl) values (?, ?) on conflict do nothing"
  );
  $sth->execute($md5, $line);
  return 0 + $sth->rows;
}

sub _jsonl_identity {
  die "_jsonl_identity(jsonl)" unless @_ == 1;
  my ($line) = @_;
  my $raw = _jsonl_raw_payload($line);
  return (_raw_md5(defined($raw) ? $raw : $line), $raw);
}

sub _jsonl_raw_payload {
  die "_jsonl_raw_payload(jsonl)" unless @_ == 1;
  my ($line) = @_;
  my $arr = eval { json->decode($line) };
  return undef unless ref($arr) eq 'ARRAY' && defined $arr->[0] && !ref($arr->[0]);
  return $arr->[0];
}

sub _raw_md5 {
  die "_raw_md5(raw)" unless @_ == 1;
  my ($raw) = @_;
  require Msg::Msg;
  return md5_hex(Msg::Msg::as_octets($raw));
}

sub _remember_raw_message_id {
  die "_remember_raw_message_id(md5, raw)" unless @_ == 2;
  my ($md5, $raw) = @_;
  my $message_id = _raw_message_id($raw) // return 0;
  _remember_message_id($md5, $message_id);
  return 1;
}

sub _raw_message_id {
  die "_raw_message_id(raw)" unless @_ == 1;
  my ($raw) = @_;
  require Msg::Msg;
  my $msg = eval { Msg::Msg->new($raw) };
  return undef unless $msg;
  return $msg->message_id;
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
  _remember_message_id($md5, $msg->message_id);

  my @headers = map { [ $md5, 'eml', $_->[0], $_->[1] ] } @{ $msg->all_headers };
  _insert_rows(header => [qw(md5 source name value)], \@headers);

  my $lines = $msg->body_lines;
  my @body = map { [ $md5, 'eml', $_, $lines->[$_] ] } 0 .. $#$lines;
  _insert_rows(body => [qw(md5 source seq line)], \@body, 'ON CONFLICT DO NOTHING');

  return 1;
}

sub _remember_message_id {
  die "_remember_message_id(md5, message_id)" unless @_ == 2;
  my ($md5, $message_id) = @_;
  return 0 unless defined($message_id) && length($message_id);
  PgDb->dbh->do(
    'insert into raw_message_id (md5, message_id)
     select ?, ?
      where exists (select 1 from jsonl where md5 = ?)
     on conflict do nothing',
    undef, $md5, $message_id, $md5
  );
  return 1;
}

sub _insert_rows {
  die "_insert_rows(table, cols, rows[, suffix])" unless @_ == 3 || @_ == 4;
  my ($table, $cols, $rows, $suffix) = @_;
  return 0 unless @$rows;

  my $col_list = join(', ', @$cols);
  my $row_marks = '(' . join(', ', ('?') x @$cols) . ')';
  my $saved = 0;
  my @pending = @$rows;
  while (@pending) {
    my @chunk = splice(@pending, 0, 500);
    my $values = join(', ', ($row_marks) x @chunk);
    PgDb->dbh->do(
      "INSERT INTO $table ($col_list) VALUES $values " . ($suffix // ''),
      undef,
      map { @$_ } @chunk
    );
    $saved += @chunk;
  }

  return $saved;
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

sub uid_known {
  die "uid_known(account, folder, uidvalidity, uid)" unless @_ == 4;
  my ($account, $folder, $uidvalidity, $uid) = @_;
  return defined PgDb->dbh->selectrow_array(
    'SELECT 1 FROM imap_uid WHERE account=? AND folder=? AND uidvalidity=? AND uid=?',
    undef, $account, $folder, $uidvalidity, $uid
  );
}

sub remember_uid {
  die "remember_uid(account, folder, uidvalidity, uid, md5, message_id)" unless @_ == 6;
  my ($account, $folder, $uidvalidity, $uid, $md5, $message_id) = @_;
  PgDb->dbh->do(
    'INSERT INTO imap_uid (account, folder, uidvalidity, uid, md5, message_id)
     VALUES (?,?,?,?,?,?) ON CONFLICT DO NOTHING',
    undef, $account, $folder, $uidvalidity, $uid, $md5, $message_id
  );
}

sub _insert_text {
  return unless $DB;
  die "_insert_text(table, column, text)" unless @_ == 3;
  my ($table, $column, $text) = @_;
  die "$column text required" unless defined $text;

  state %sth;
  my $key = "$table.$column";
  $sth{$key} //= PgDb->dbh->prepare(
    "insert into $table ($column) values (?)"
  );
  $sth{$key}->execute($text);
  return 0 + $sth{$key}->rows;
}

1;
