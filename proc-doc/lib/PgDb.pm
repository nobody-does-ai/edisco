package PgDb;
use DBI;
use Nobody::PP;
use Carp::Always;
use Nobody::Util;
use common::sense;
use vars qw(%opt);
our($dsn,$dbh);
sub import {
  my ($class, @args) = @_;
  return unless @args;

  my %arg;
  if (@args == 1) {
    %arg = (dbname => $args[0]);
  } elsif (@args % 2 == 0) {
    %arg = @args;
  } else {
    die "usage: use PgDb [dbname => NAME | dsn => DSN]\n";
  }

  my $dbname = delete $arg{dbname};
  my $new_dsn = delete $arg{dsn};
  die "unknown PgDb import option(s): " . join(", ", sort keys %arg) . "\n"
    if keys %arg;
  die "PgDb import accepts dbname or dsn, not both\n"
    if defined($dbname) && defined($new_dsn);

  $new_dsn = "dbi:Pg:dbname=$dbname" if defined $dbname;
  set_dsn($new_dsn) if defined $new_dsn;
}

sub set_dsn {
  shift if safe_isa($_[0], "PgDb");
  die "set_dsn(dsn)" unless @_ == 1;
  my ($new_dsn) = @_;
  die "dsn required\n" unless defined($new_dsn) && length($new_dsn);
  die "cannot change PgDb dsn after connecting\n"
    if defined($dbh) && defined($dsn) && $dsn ne $new_dsn;
  die "conflicting PgDb dsn: $dsn vs $new_dsn\n"
    if defined($dsn) && $dsn ne $new_dsn;
  $dsn = $new_dsn;
  return $dsn;
}

sub dsn {
  $dsn//= "dbi:Pg:";
  return $dsn;
}
sub dbh {
  $dbh //= DBI->connect(dsn, "", "", { 
      AutoCommit => 1, 
      RaiseError => 1, 
      PrintError => 0 
    });
  _trace_sql($dbh);
  return $dbh;
}
sub _trace_sql {
  die "_trace_sql(dbh)" unless @_ == 1;
  my ($dbh) = @_;
  state $done;
  return if $done++;

  my $trace = $ENV{PGDB_TRACE_SQL};
  return unless defined($trace) && length($trace);

  my ($level, $file);
  if ($trace =~ /\A(\d+)(?:=(.+))?\z/) {
    ($level, $file) = ($1, $2);
    $level = 2 if $level == 1;
  } elsif ($trace eq 'stderr') {
    $level = 2;
  } else {
    ($level, $file) = (2, $trace);
  }

  $dbh->trace(0 + $level, defined($file) ? $file : ());
}
sub throw_err($) {
  shift if safe_isa($_[0],"PgDb");
  my($sql)=shift;
  push(@_,"-"x40,"\n");
  push(@_,"processing sql: \n\n$sql\n\n");
  push(@_,"-"x40,"\n");
  push(@_,"ERROR: ", dbh->errstr, "\n");
  push(@_,"-"x40,"\n");
  local($_)=join("",@_);
  warn $_;
  die $_;
};
sub prepare {
  shift if safe_isa($_[0],"PgDb");
  my($sth)=shift;
  unless(ref($sth)){
    $sth=dbh->prepare($sth);
    throw_err($@) unless defined $sth;
  };
  return $sth;
}
sub execute {
  my($class)=shift if $_[0]->isa("PgDb");
  my($sth)=prepare(shift);
  $sth->execute;
  $sth;
};
sub insert {
  shift if($_[0]->isa("PgDb"));
  my($tab)=shift;
  my(@head)=@{+shift};
  my($body)=join(', ', map { '?' } @head);
  my($head)=join(', ', @head);
  my($sql)="insert into $tab ( $head ) values ( $body );";
  my($ddl)="$sql";
  local(@_)=map { @$_ } shift;
  for my $i(keys @_){
    my($obj)=$_[$i];
    $obj=[ map { $obj->{$_} } @head ] if ref($obj)eq'HASH';
    die "expected a hash or array" unless ref($obj)eq'ARRAY';
    $_[$i]=$obj;
  };
  my($sth)=prepare($sql); 
  for(@_){
    $@="";
    $sth->execute(map { $_ eq '' ? undef : $_ } @$_);
    eex($@) if $@;
  };
};
sub copy_bulk {
  shift if safe_isa($_[0],"PgDb");
  local(@_)=@_;
  shift if($_[0]->isa("PgDb"));
  my($tab) = shift;
  my($cols) = shift;
  my($rows) = shift;
  return unless @$rows;
#      eex( { tab=>$tab, cols=>$cols, rows=>$rows } );
  my(@head) = @{$cols};
  my($head) = join(", ",@head);
  my($body) = join(", ", map { "?" } @head);
  my($sql) = (
    "COPY $tab ($head) FROM STDIN ".
    " WITH (FORMAT text, DELIMITER E'\t', NULL '\\N')"
  );
  my($sth) = dbh->prepare($sql);
  my(@rows)=grep { defined } @$rows;
  for my $row(@rows){
    if(ref($row)eq'HASH'){
      $row=[ map { $row->{$_} } @head ];
    };
    if(ref($row)eq'ARRAY'){
      local(@_)=@$row;
      for(@_){
        $_="\\N" unless length;
      };
      $row=join("\t",grep{s{\t}{ }g;1} @_);
    } else {
      die "expected ARRAY or HASH, got ",pp($row);
    };
  };
  $sth->execute();
  die "$@" if "$@";
  dbh->pg_putcopydata(join("\n",@rows,""));
  dbh->pg_endcopy();
}
sub hash_fetch {
  shift if safe_isa($_[0],"PgDb");
  local(@_)=@_;
  my($sth)=execute(shift);
  die "extra args: @_" if @_;
  while(my $row=$sth->fetchrow_hashref) {
    push(@_,$row);
  };
  return \@_;
};
sub fetchall_arrayref {
  unshift(@_,"PgDb") unless $_[0]->isa("PgDb");
  my($class)=shift;
  my($sth)=execute(shift);
  die "extra args: @_" if @_;
  $sth->fetchall_arrayref;
};
1;
