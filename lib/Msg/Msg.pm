package Msg::Msg;
use common::sense;
use Nobody::Util;
use Digest::MD5 qw( md5_hex );
use Encode qw(encode);
use Time::Piece;
use POSIX qw( strftime );
require Exporter;
our @ISA = qw(Exporter);
our @EXPORT_OK = qw(md5_from_filename as_octets);

sub new {
    my ($class, $raw, @opts) = @_;
    my $self = bless({}, ref($class) || $class);
    my %opts;
    if (@opts == 1 && ref($opts[0]) eq 'HASH') {
        %opts = %{$opts[0]};
    } else {
        die "Msg->new options must be key/value pairs" if @opts % 2;
        %opts = @opts;
    }
    my $msgdir = delete $opts{msgdir};
    $msgdir = delete $opts{maildir} if !defined($msgdir) && exists $opts{maildir};
    die "unknown Msg->new options: " . join(", ", sort keys %opts) if keys %opts;

    if (safe_isa($raw, 'Path::Tiny')) {
        $raw = $raw->slurp_raw;
    } elsif (ref($raw)) {
        die "Non Path::Tiny ref passed";
    } elsif (!defined($raw)) {
        die "path/raw must be defined";
    }

    $self->msgdir($msgdir) if defined $msgdir;
    $self->set_raw($raw);
    return $self;
}
sub set_raw {
  my ($self, $raw) = @_;
  die "raw data must be defined" unless defined $raw;
  $self->{raw} = as_octets($raw);
  delete @{$self}{qw(mid message-id date from to subject)};
  %{$self} = (%{$self}, %{$self->parse_headers});
  return $self;
}
sub raw {
  my ($self) = shift;
  for($self->{raw}){
    die "no raw data" unless defined;
    return $_;
  };
}

# Explicit accessors
sub mid   { $_[0]->{mid} }
sub message_id { $_[0]->{mid} }
sub from  { $_[0]->{from} }
sub to    { $_[0]->{to} }
sub date  { $_[0]->{date} }
sub subject { $_[0]->{subject} }
sub msgdir {
  my ($self, @msgdir) = @_;
  die "msgdir takes at most one value" if @msgdir > 1;
  $self->{msgdir} = coerce_msgdir($msgdir[0]) if @msgdir;
  return $self->{msgdir};
}

sub md5 {
  md5_hex(shift->raw);
}

sub body {
  my ($self) = @_;
  my ($body) = $self->raw =~ /\A.*?\r?\n\r?\n(.*)\z/s;
  $body //= '';
  $body =~ s/\r\n/\n/g;
  $body =~ s/\r/\n/g;
  return $body;
}

sub md5_from_filename {
  my ($filename) = @_;
  return undef unless defined $filename;
  return lc($1) if $filename =~ /\A(?:\d{8}-\d{6}-)?([0-9a-f]{32})\.eml\z/i;
  return undef;
}
sub as_octets {
  my ($value) = @_;
  return undef unless defined $value;
  return utf8::is_utf8($value) ? encode('UTF-8', $value) : $value;
}
sub filename {
    my ($self) = @_;
    my $epoch = $self->epoch;
    my $stamp = POSIX::strftime('%Y%m%d-%H%M%S', gmtime($epoch));
    return join('', $stamp, '-', $self->md5, ".eml");
}

sub epoch {
    my ($self) = @_;
    my $epoch = 0;
    
    if ($self->date) {
        # Use the message Date header when possible; otherwise sort parse
        # failures deterministically at the Unix epoch.
        eval {
            local($_)=$self->date;
            s{\s+$}{};
            s{\s*\([A-Z][A-Z][A-Z]\)$}{};
            my $tp = Time::Piece->strptime($_, "%a, %d %b %Y %H:%M:%S %z");
            $epoch = $tp->epoch;
        };
        if ($@) {
            eval {
                my $tp = Time::Piece->strptime($self->date, "%Y%m%d-%H%M%S");
                $epoch = $tp->epoch;
            };
        }
    }

    return $epoch;
}

sub save {
    my ($self, @msgdir) = @_;
    die "save takes at most one msgdir" if @msgdir > 1;
    $self->msgdir($msgdir[0]) if @msgdir;
    my $msgdir = $self->msgdir // die "msgdir required to save message";
    return $msgdir->write_maildir_message($self->filename, $self->raw);
}

sub coerce_msgdir {
    my ($msgdir) = @_;
    return undef unless defined $msgdir;
    return $msgdir if safe_isa($msgdir, 'Msg::Dir');

    require Msg::Dir;
    return Msg::Dir->new($msgdir) if ref($msgdir) eq 'HASH';
    return Msg::Dir->new(maildir => $msgdir)
        if !ref($msgdir) || safe_isa($msgdir, 'Path::Tiny');
    die "msgdir must be a Msg::Dir, maildir path, or Msg::Dir constructor hash";
}

sub all_headers {
  my ($self) = @_;
  my $raw = $self->{raw};
  my ($hdr) = $raw =~ /\A(.*?\r?\n)\r?\n/s;
  $hdr //= $raw;
  $hdr =~ s/\r?\n([ \t])/$1/g;  # unfold continuations
  my @pairs;
  while ($hdr =~ /^([^:\r\n]+):\s*(.*?)\s*$/mg) {
    push @pairs, [ lc($1), $2 ];
  }
  return \@pairs;
}

sub body_lines {
  my ($self) = @_;
  return [ split /\n/, $self->body ];
}

sub parse_headers {
  my ($self) = @_;
  my $raw = $self->{raw};
  my %h;

  # Parse headers procedurally from raw bytes
  my ($hdr) = $raw =~ /\A(.*?\r?\n)\r?\n/s;
  $hdr //= $raw;
  $hdr =~ s/\r?\n[ \t]+/ /g;

  for my $field (qw(Message-ID Date From To Subject)) {
    if ($hdr =~ /^$field:\s*(.*?)\r?\n/im) {
      my $v = $1;
      $v =~ s/\s+$//;
      my $key = lc($field);
      $h{$key} = $v;
      $h{mid} = $v if $field eq 'Message-ID';
    }
  }

  if (defined $h{mid}) {
    $h{mid} =~ s/^\s*<//;
    $h{mid} =~ s/>\s*$//;
    $h{mid} =~ s/\s+$//;
  }
  return \%h;
}

1;
