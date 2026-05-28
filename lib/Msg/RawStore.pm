package Msg::RawStore;
use common::sense;
use Exporter qw(import);
use PgDb;
use Nobody::JSON qw(jsonl);
use XML::LibXML ();

our @EXPORT_OK = qw(
  ensure_raw_tables
  save_gmail_raw
  save_jsonl_line
  save_xmll
  save_xmll_line
  save_xmll_document
  save_xmll_file
  xmll_strings_from_document
  xmll_strings_from_file
);

sub ensure_raw_tables {
  state $done;
  return if $done;

  my $dbh = PgDb->dbh;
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

  $done = 1;
  return 1;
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

sub _insert_text {
  die "_insert_text(table, column, text)" unless @_ == 3;
  my ($table, $column, $text) = @_;
  die "$column text required" unless defined $text;

  ensure_raw_tables();

  state %sth;
  my $key = "$table.$column";
  $sth{$key} //= PgDb->dbh->prepare(
    "insert into $table ($column) values (?) on conflict do nothing"
  );
  $sth{$key}->execute($text);
  return 0 + $sth{$key}->rows;
}

1;
