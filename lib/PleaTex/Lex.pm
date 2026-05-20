package PleaTex::Lex;
use Nobody::Util;
use PleaTex::Node;

sub new {
  my ($class, $src, %args) = @_;
  my $self = bless {
    src     => $src = path($src),
    doc     => [],
    cases   => [],
    warnings => [],
    cap_dir => $args{cap_dir} ? path($args{cap_dir}) : undef,
    case    => $args{case},
  }, $class;
  $self->parse;
  $self;
}

sub doc      { $_[0]{doc}      }
sub warnings { @{$_[0]{warnings}} }
sub src      { $_[0]{src}      }
sub cases    { @{$_[0]{cases}} }

sub _slurp_source {
  my ($self) = @_;
  my @lines = map { s/\r$//r } split /\n/, $self->{src}->slurp_utf8, -1;
  my @out;
  die $self->{src} . ": first line must be \@cases\n"
    unless @lines && $lines[0] =~ /^\@cases\s+(.+)/;
  $self->{cases} = [ split ' ', $1 ];
  shift @lines;
  if (defined(my $case = $self->{case})) {
    my $dir = $self->{cap_dir} or die "@cases requires cap_dir\n";
    my $cap = $dir->child("$case.md");
    die "$cap: caption not found\n" unless -e "$cap";
    push @out, map { s/\r$//r } split /\n/, $cap->slurp_utf8, -1;
  }
  for my $line (@lines) {
    push @out, $line;
  }
  join "\n", @out;
}

# ---------------------------------------------------------------------------
# List type hierarchy — nested list must be strictly deeper than parent
# ---------------------------------------------------------------------------

my %DEPTH = (num => 1, alpha => 2, bullet => 3);

# ---------------------------------------------------------------------------
# Line classification
# ---------------------------------------------------------------------------

sub _classify {
  local ($_) = $_[0];
  return "blank"        if /^\s*$/;
  return "close_num"    if /^\.\s*$/;
  return "close_alpha"  if /^\)\s*$/;
  return "close_bullet" if /^\s*\*\s*$/;
  return "num"          if /^\.\s+\S/;
  return "alpha"        if /^\)\s+\S/;
  return "bullet"       if /^\s*\*\s+\S/;
  return "head2"        if /^##\s+/;
  return "head1"        if /^#\s+/;
  return "cmd"          if /^---+$/;
  return "quote"        if /^>/;
  return "text";
}

sub _item_text {
  local ($_) = $_[0];
  return $1 if /^\.\s+(\S.*)/;
  return $1 if /^\)\s+(\S.*)/;
  return $1 if /^\s*\*\s+(\S.*)/;
  return '';
}

sub _skip_blanks {
  my ($lines) = @_;
  shift @$lines while @$lines && $lines->[0] =~ /^\s*$/;
}

# ---------------------------------------------------------------------------
# Recursive descent parser
# ---------------------------------------------------------------------------

sub parse_doc {
  my ($self, $lines) = @_;
  my @doc;
  while (@$lines) {
    my $c = _classify($lines->[0]);
    if ($c eq "blank") {
      shift @$lines;
      push @doc, PleaTex::Node::Blank->new;
    } elsif ($c eq "head1") {
      (shift @$lines) =~ /^#\s+(.+)/;
      push @doc, PleaTex::Node::Heading->new(level => 1, text => $1);
    } elsif ($c eq "head2") {
      (shift @$lines) =~ /^##\s+(.+)/;
      push @doc, PleaTex::Node::Heading->new(level => 2, text => $1);
    } elsif ($c eq "cmd") {
      shift @$lines;
      push @doc, PleaTex::Node::Command->new(name => "doublespacing");
    } elsif ($c eq "quote") {
      push @doc, $self->parse_quote($lines);
    } elsif ($c eq "num" || $c eq "alpha" || $c eq "bullet") {
      push @doc, $self->parse_list($lines, $c);
    } elsif ($c =~ /^close_/) {
      warn "orphaned close marker: $lines->[0]\n";
      shift @$lines;
    } else {
      push @doc, $self->parse_para($lines);
    }
  }
  return \@doc;
}

sub parse_list {
  my ($self, $lines, $type) = @_;
  my @items;
  while (@$lines) {
    _skip_blanks($lines);
    last unless @$lines;
    my $c = _classify($lines->[0]);
    if ($c eq "close_$type") { shift @$lines; last }
    last if $c ne $type;
    push @items, $self->parse_item($lines, $type);
  }
  return PleaTex::Node::List->new(type => $type, items => \@items);
}

sub parse_item {
  my ($self, $lines, $type) = @_;
  my @buf = (_item_text(shift @$lines));
  my @blocks;
  while (@$lines) {
    my $c = _classify($lines->[0]);
    if ($c eq "blank") {
      _skip_blanks($lines);
      last unless @$lines;
      $c = _classify($lines->[0]);
      if ($c eq "num" || $c eq "alpha" || $c eq "bullet") {
        if (($DEPTH{$c} // 0) > ($DEPTH{$type} // 0)) {
          push @blocks, $self->parse_list($lines, $c);
          next;
        }
        last;
      }
      last if $c =~ /^close_/ || $c eq "head1" || $c eq "head2" || $c eq "cmd";
      push @blocks, $c eq "quote" ? $self->parse_quote($lines) : $self->parse_para($lines);
      next;
    }
    last if $c eq $type || $c =~ /^close_/;
    if ($c eq "quote") {
      push @blocks, $self->parse_quote($lines);
      next;
    }
    my $line = shift @$lines;
    $line =~ s/^\s+|\s+$//g;
    push @buf, $line if length $line;
  }
  return PleaTex::Node::Item->new(
    text => join(" ", @buf),
    (@blocks ? (blocks => \@blocks) : ()),
  );
}

sub parse_para {
  my ($self, $lines) = @_;
  my @buf;
  while (@$lines) {
    last if _classify($lines->[0]) ne "text";
    my $line = shift @$lines;
    $line =~ s/^\s+|\s+$//g;
    push @buf, $line if length $line;
  }
  return PleaTex::Node::Paragraph->new(text => join(" ", @buf));
}

sub parse_quote {
  my ($self, $lines) = @_;
  my @buf;
  while (@$lines && $lines->[0] =~ /^>\s*(.*)/) {
    push @buf, $1;
    shift @$lines;
  }
  return PleaTex::Node::Blockquote->new(text => join(" ", @buf));
}

# ---------------------------------------------------------------------------
# Top-level parse and rewrite
# ---------------------------------------------------------------------------

sub parse {
  my ($self) = @_;
  my @lines = split(/\n/, $self->_slurp_source);
  $self->{doc} = $self->parse_doc(\@lines);
}

sub rewrite {
  my ($self) = @_;
  my $src = $self->{src};
  my ($rewritten, $changes) = _rewrite_source($src->slurp_utf8);
  if ($changes) {
    $src->spew_utf8($rewritten);
    say STDERR "$src: rewrote $changes item spacing issue(s)";
  }
  return $changes;
}

sub _rewrite_source {
  my ($text) = @_;
  my (@out, $had_item, $changes) = ((), 0, 0);
  for (split(/\n/, $text, -1)) {
    if (/^\s*$/ || /^\.\s*$/ || /^\)\s*$/ || /^\s*\*\s*$/ || /^---+$/ || /^[#]{1,2}\s+/) {
      $had_item = 0; push @out, $_;
    } elsif (/^(\.)(\s*)(.+)$/) {
      push(@out, ""), $changes++ if $had_item;
      $_ = ". $3", $changes++ unless length $2;
      $had_item = 1; push @out, $_;
    } elsif (/^(\s*)(\*)(\s*)(.+)$/) {
      push(@out, ""), $changes++ if $had_item;
      $_ = "$1* $4", $changes++ unless length $3;
      $had_item = 1; push @out, $_;
    } elsif (/^(\))(\s*)(.+)$/) {
      push(@out, ""), $changes++ if $had_item;
      $_ = ") $3", $changes++ unless length $2;
      $had_item = 1; push @out, $_;
    } else {
      push @out, $_;
    }
  }
  return (join("\n", @out), $changes);
}

1;
