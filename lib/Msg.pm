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
our @EXPORT_OK = qw(mail_filename md5_from_filename as_octets);

sub new {
    my ($class, $raw) = @_;
    my $self = bless({}, ref($class) || $class);

    if (safe_isa($raw, 'Path::Tiny')) {
        $raw = $raw->slurp_raw;
    } elsif (ref($raw)) {
        die "Non Path::Tiny ref passed";
    } elsif (!defined($raw)) {
        die "path/raw must be defined";
    }

    $self->{raw} = $raw;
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

# Canonical file sorting target identifier
sub target_subfolder {
    my ($self) = @_;
    return ($self->fr =~ /(cmplaw\.com|dan\.|sarah\.)/i) ? 'counsel' : 'enemy';
}
sub md5 {
  md5_hex(shift->raw);
}
sub md5_from_filename {
  my ($filename) = @_;
  return undef unless defined $filename;
  return $1 if $filename =~ /\A([0-9a-f]{32})\.eml\z/i;
  return undef;
}
sub as_octets {
  my ($value) = @_;
  return undef unless defined $value;
  return utf8::is_utf8($value) ? encode('UTF-8', $value) : $value;
}
sub filename {
    my ($self) = @_;
    my $epoch = 0;
    
    if ($self->date) {
        # Use the message Date header when possible; otherwise sort parse
        # failures deterministically at the Unix epoch.
        eval {
            my $tp = Time::Piece->strptime($self->date, "%a, %d %b %Y %H:%M:%S %z");
            $epoch = $tp->epoch;
        };
        if ($@) {
            eval {
                my $tp = Time::Piece->strptime($self->date, "%Y%m%d-%H%M%S");
                $epoch = $tp->epoch;
            };
        }
    }
    
    my $stamp = POSIX::strftime('%Y%m%d-%H%M%S', gmtime($epoch));
    return join('', $stamp, '-', $self->md5, ".eml");
}

# Moves data cleanly into the Maildir while separating your counsel
sub process_to_archive {
    my ($self, $dir_obj) = @_;
    die "Archive (MsgDir) object required" unless safe_isa($dir_obj, 'MsgDir');
    
    # Process into either 'counsel' or 'enemy'
    my $sub = $self->target_subfolder();
    my $m_dir = MsgDir->new(maildir => $dir_obj->child($sub));
    
    my $cooked = $self->cook_message($dir_obj->child('inc'));
    return $m_dir->write_maildir_message($self->filename, $cooked);
}

sub cook_message {
    my ($self, $incdir) = @_;
    $incdir->mkpath unless -d $incdir;
    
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
            my $fn = $self->save_attachment($incdir, $ct, $part);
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

sub save_attachment {
    my ($self, $incdir, $ct, $part) = @_;
    my $bytes = $part->body;
    return undef unless defined $bytes && length($bytes);
    
    my $md5 = md5_hex($bytes);
    my %ext_map = ('image/jpeg'=>'jpg', 'image/png'=>'png', 'application/pdf'=>'pdf');
    my $ext = $ext_map{$ct} // 'bin';
    my $fn = "${md5}.${ext}";
    
    my $dst = $incdir->child($fn);
    unless ($dst->exists) {
        $dst->spew_raw($bytes);
    }
    return $fn;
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
