package Msg;
use common::sense;
use Nobody::Util;
use Digest::MD5 qw( md5_hex );
use Encode qw(encode);
use Email::MIME;
use Time::Piece;
use POSIX qw( strftime );
BEGIN {
    $Email::MIME::ContentType::STRICT_PARAMS = 0;
}
require Exporter;
our @ISA = qw(Exporter);
our @EXPORT_OK = qw(md5_from_filename as_octets save_attachment_bytes emit_email);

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
    my $cook = delete $opts{cook} // 0;
    die "unknown Msg->new options: " . join(", ", sort keys %opts) if keys %opts;

    if (safe_isa($raw, 'Path::Tiny')) {
        $raw = $raw->slurp_raw;
    } elsif (ref($raw)) {
        die "Non Path::Tiny ref passed";
    } elsif (!defined($raw)) {
        die "path/raw must be defined";
    }

    $self->msgdir($msgdir) if defined $msgdir;
    $self->_set_raw($raw);
    $self->cook if $cook;
    return $self;
}
sub _set_raw {
  my ($self, $raw) = @_;
  die "raw data must be defined" unless defined $raw;
  $self->{raw} = as_octets($raw);
  delete @{$self}{qw(mid message-id date from to subject)};
  %{$self} = (%{$self}, %{$self->parse_headers()});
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
  $self->{msgdir} = _coerce_msgdir($msgdir[0]) if @msgdir;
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

sub cook {
    my ($self, @msgdir) = @_;
    die "cook takes at most one msgdir" if @msgdir > 1;
    $self->msgdir($msgdir[0]) if @msgdir;
    my $msgdir = $self->msgdir // die "msgdir required to cook message";
    return $self->_set_raw($self->cook_message($msgdir->inc));
}

sub save {
    my ($self, @msgdir) = @_;
    die "save takes at most one msgdir" if @msgdir > 1;
    $self->msgdir($msgdir[0]) if @msgdir;
    my $msgdir = $self->msgdir // die "msgdir required to save message";
    return $msgdir->write_maildir_message($self->filename, $self->raw);
}

sub _coerce_msgdir {
    my ($msgdir) = @_;
    return undef unless defined $msgdir;
    return $msgdir if safe_isa($msgdir, 'MsgDir');

    require MsgDir;
    return MsgDir->new($msgdir) if ref($msgdir) eq 'HASH';
    return MsgDir->new(maildir => $msgdir)
        if !ref($msgdir) || safe_isa($msgdir, 'Path::Tiny');
    die "msgdir must be a MsgDir, maildir path, or MsgDir constructor hash";
}

sub cook_message {
    my ($self, $inc) = @_;
    $inc->mkpath unless -d $inc;
    
    my $email = Email::MIME->new($self->raw);
    my $body = '';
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
            my $fn = $self->save_attachment($inc, $ct, $part);
            push @att_files, $fn if defined $fn;
        }
    });

    # Safely append attachment references as X-headers
    my @xhdrs = map { "X-Attachment: $_" } @att_files;
    my $hdrs = $email->header_obj->as_string;
    $hdrs =~ s/\r?\n\z//;
    for my $xh (@xhdrs) { $hdrs .= "\n$xh" }
    
    return join("\n", $hdrs, "", $body);
}

sub emit_email {
    my (%a) = @_;
    my @hdr;
    push @hdr, "From: $a{from}"           if defined $a{from};
    push @hdr, "To: $a{to}"               if defined $a{to};
    push @hdr, "CC: $a{cc}"               if defined $a{cc};
    push @hdr, "Date: $a{date}"           if defined $a{date};
    push @hdr, "Message-ID: $a{mid}"      if defined $a{mid};
    push @hdr, "Subject: $a{subject}"     if defined $a{subject};
    push @hdr, @{ $a{xhdrs} // [] };
    return join("\n", @hdr, '', $a{body} // '');
}

sub save_attachment_bytes {
    my ($inc, $ct, $bytes) = @_;
    return undef unless defined $bytes && length($bytes);
    my $md5 = md5_hex($bytes);
    my %ext_map = ('image/jpeg'=>'jpg', 'image/png'=>'png', 'application/pdf'=>'pdf');
    my $ext = $ext_map{$ct} // 'bin';
    my $fn = "${md5}.${ext}";
    my $dst = $inc->child($fn);
    $dst->spew_raw($bytes) unless $dst->exists;
    return $fn;
}

sub save_attachment {
    my ($self, $inc, $ct, $part) = @_;
    return save_attachment_bytes($inc, $ct, $part->body);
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
