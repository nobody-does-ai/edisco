package Msg::Dir;
use common::sense;
use Nobody::Util;
use Nobody::JSON qw(json);
use Msg::Msg ();
require Exporter;
our @ISA = qw(Exporter);
our @EXPORT = qw(write_maildir_message);

sub new {
  my $class = shift;
  return $class->child('new', @_) if ref($class);

  my %args = (@_ == 1 && ref($_[0]) eq 'HASH') ? %{$_[0]} : @_;

  my $self = bless(\%args, $class);
#      $self->{keys}=[ keys %{$self->{targets}} ];
#      $self->next_tgt;
  $self->{maildir}=path($self->{maildir});
  $self->child($_)->mkpath for qw(cur new tmp inc);
  $self->_load_index;
  eex(\%args);
  return $self;
}
sub next_tgt {
  my($self)=shift;
  eex($self);
  $self->{key}=shift @{$self->{keys}};
  $self->{maildir}=path($self->{targets}{$self->{key}});
  eex($self);
  $self;
};
sub maildir { shift->{maildir} }
sub child   { shift->maildir->child(@_) }
sub cur     { shift->child('cur', @_) }
sub tmp     { shift->child('tmp', @_) }
sub inc     { shift->child('inc', @_) }
sub idx     { shift->{idx} }
sub idx_file { shift->child('index.json') }

sub msg {
  my ($self, $raw, @opts) = @_;
  return Msg::Msg->new($raw, @opts, msgdir => $self);
}

sub message_files {
  my ($self, @folders) = @_;
  @folders = qw(cur new) unless @folders;

  my @files;
  for my $folder (@folders) {
    my $dir = $self->child($folder);
    next unless -d $dir;
    push @files, sort grep { -f $_ && $_->basename !~ /^\./ } $dir->children;
  }
  return @files;
}

sub messages {
  my ($self, @folders) = @_;
  return map { $self->msg($_) } $self->message_files(@folders);
}

sub _load_index {
  my ($self) = @_;
  my $idx_file = $self->idx_file;
  $idx_file->spew("{}") unless $idx_file->exists;

  my $idx = json->load($idx_file);
  $idx = {} unless ref($idx) eq 'HASH';
  $idx->{version} //= 1;
  $idx->{folder}  //= $self->{target_label};
  $idx->{uidvalidity} //= undef;
  $idx->{messages} //= {};
  $idx->{uids}     //= {};
  $self->{idx} = $idx;
  return $idx;
}

sub save_index {
  my ($self) = @_;
  json->save($self->idx_file, $self->idx);
}

sub set_folder {
  my ($self, $folder) = @_;
  $self->idx->{folder} = $folder;
}

sub set_uidvalidity {
  my ($self, $value) = @_;
  $self->idx->{uidvalidity} = $value;
}

sub message_record {
  my ($self, $mid) = @_;
  return $self->idx->{messages}{$mid};
}

sub uid_known {
  my ($self, $uid) = @_;
  return defined $self->idx->{uids}{$uid};
}

sub remember_message {
  my ($self, $msg, $uid) = @_;
  my $mid = $msg->mid;
  my $md5 = $msg->md5;
  die "message id required" unless defined $mid && length $mid;

  $self->idx->{messages}{$mid} = {
    md5     => $md5,
    uid     => $uid,
    date    => $msg->date,
    from    => $msg->from,
    to      => $msg->to,
    subject => $msg->subject,
  };
  $self->idx->{uids}{$uid} = $mid if defined $uid;
  return $self->idx->{messages}{$mid};
}

sub remember_uid {
  my ($self, $uid, $mid) = @_;
  return unless defined $uid && defined $mid;
  $self->idx->{uids}{$uid} = $mid;
  $self->idx->{messages}{$mid}{uid} //= $uid if exists $self->idx->{messages}{$mid};
}

sub drop_message_by_mid {
  my ($self, $mid) = @_;
  my $rec = $self->idx->{messages}{$mid} or return;
  my $uid = $rec->{uid};
  delete $self->idx->{uids}{$uid} if defined $uid;
  delete $self->idx->{messages}{$mid};
}

sub drop_messages_by_md5_filename {
  my ($self, $filename) = @_;
  my $md5 = Msg::Msg::md5_from_filename($filename) // return;
  for my $mid (keys %{$self->idx->{messages}}) {
    my $r = $self->idx->{messages}{$mid} || next;
    next unless defined $r->{md5} && $r->{md5} eq $md5;
    $self->drop_message_by_mid($mid);
  }
}

sub reconcile_index_with_message_files {
  my ($self, @folders) = @_;
  @folders = qw(cur new) unless @folders;

  my %have;
  my %uid_for_mid;
  my $stats = {
    have           => \%have,
    rebuilt        => [],
    parse_errors   => [],
    no_message_id  => [],
  };

  for my $uid (keys %{$self->idx->{uids}}) {
    my $mid = $self->idx->{uids}{$uid};
    next unless defined($mid) && length($mid);
    $uid_for_mid{$mid} //= $uid;
  }

  for my $mid (keys %{$self->idx->{messages}}) {
    my $uid = $self->idx->{messages}{$mid}{uid};
    next unless defined($uid);
    $uid_for_mid{$mid} //= $uid;
    $self->remember_uid($uid, $mid);
  }

  for my $p ($self->message_files(@folders)) {
    my $msg = eval { $self->msg($p) };
    if (!$msg) {
      push @{$stats->{parse_errors}}, {
        path  => "$p",
        error => "$@",
      };
      next;
    }

    my $md5 = $msg->md5;
    $have{$md5} = $p->basename;

    my $mid = $msg->message_id;
    unless (defined($mid) && length($mid)) {
      push @{$stats->{no_message_id}}, "$p";
      next;
    }

    my $uid = $uid_for_mid{$mid};
    if (defined $self->message_record($mid)) {
      $self->remember_uid($uid, $mid) if defined($uid);
      next;
    }

    $self->remember_message($msg, $uid);
    push @{$stats->{rebuilt}}, {
      path => "$p",
      mid  => $mid,
      uid  => $uid,
      md5  => $md5,
    };
  }

  return $stats;
}

sub has_message_file {
  my ($self, $filename) = @_;
  return $self->child('cur', $filename)->exists || $self->child('new', $filename)->exists;
}

sub write_maildir_message {
  my ($self, @rest) = @_;

  if (!ref($self)) {
    my $maildir = Msg::Dir->new(maildir => $self);
    return $maildir->write_maildir_message(@rest);
  }

  die "usage: write_maildir_message(filename, bytes) or write_maildir_message(bytes)"
    unless @rest == 1 || @rest == 2;

  my ($filename, $bytes) = @rest == 2 ? @rest : (undef, $rest[0]);
  die "message bytes required" unless defined $bytes;
  $bytes = Msg::Msg::as_octets($bytes);
  $filename //= $self->msg($bytes)->filename;

  my $tmp = $self->tmp($filename);
  my $new = $self->new($filename);
  $tmp->spew_raw($bytes);
  $tmp->move($new);
  return $new;
}

sub promote_staged {
  my ($self) = @_;
  my $new_dir = $self->new;
  my $promoted = 0;

  for my $p (sort grep { -f $_ && $_->basename !~ /^\./ } $new_dir->children) {
    my $target = $self->cur($p->basename);
    if ($target->exists) {
      $p->remove;
    } else {
      $p->move($target);
      $promoted++;
    }
  }

  return $promoted;
}

1;
