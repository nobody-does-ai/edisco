package PleaTex::Lex;
use Nobody::Util;
use PleaTex::Node;

sub new {
  my ($class, $src) = @_;
  my $self = bless { src => path($src), doc => [], warnings => [] }, $class;
  $self->_parse;
  $self;
}

sub doc      { $_[0]{doc}      }
sub warnings { @{$_[0]{warnings}} }
sub src      { $_[0]{src}      }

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
  my (@out, $paragraph_has_item, $changes) = ((), 0, 0);
  for (split(/\n/, $text, -1)) {
    if (/^\s*$/ || /^\.\s*$/ || /^\)\s*$/ || /^\s*\*\s*$/ || /^---+$/ || /^[#]{1,2}\s+/) {
      $paragraph_has_item = 0;
      push @out, $_;
    } elsif (/^(\.)(\s*)(.+)$/) {
      push(@out, ""), $changes++ if $paragraph_has_item;
      $_ = ". $3", $changes++ unless length $2;
      $paragraph_has_item = 1;
      push @out, $_;
    } elsif (/^(\s*)(\*)(\s*)(.+)$/) {
      push(@out, ""), $changes++ if $paragraph_has_item;
      $_ = "$1* $4", $changes++ unless length $3;
      $paragraph_has_item = 1;
      push @out, $_;
    } elsif (/^(\))(\s*)(.+)$/) {
      push(@out, ""), $changes++ if $paragraph_has_item;
      $_ = ") $3", $changes++ unless length $2;
      $paragraph_has_item = 1;
      push @out, $_;
    } else {
      push @out, $_;
    }
  }
  return (join("\n", @out), $changes);
}

sub _warn_item_spacing {
  my ($warnings, $path, $line, $marker, $space, $had_item) = @_;
  push @$warnings, "$path:$line: warning: list item marker '$marker' should be followed by a space"
    unless length $space;
  push @$warnings, "$path:$line: warning: list item should be separated from the previous marked item by a blank line"
    if $$had_item;
  $$had_item = 1;
}

sub _parse {
  my ($self) = @_;
  my $path = $self->{src};
  my $text = $path->slurp_utf8;
  my (@doc, @warnings, @buf);
  my ($pending, $had_item) = (undef, 0);

  my $flush = sub {
    return unless @buf;
    my $text = join(" ", @buf);
    my $node =
      !defined($pending)           ? PleaTex::Node::Paragraph->new(text => $text) :
      $pending eq "blockquote"     ? PleaTex::Node::Blockquote->new(text => $text) :
                                     PleaTex::Node::Item->new(list => $pending, text => $text);
    push @doc, $node;
    @buf = ();
    $pending = undef;
  };

  my $line = 0;
  for (split(/\n/, $text)) {
    $line++;
    s/\r//g;
    if (/^\s*$/) {
      $flush->(); $had_item = 0;
      push @doc, PleaTex::Node::Blank->new;
    } elsif (/^\.\s*$/) {
      $flush->(); $had_item = 0;
      push @doc, PleaTex::Node::Close->new(list => "num");
    } elsif (/^\)\s*$/) {
      $flush->(); $had_item = 0;
      push @doc, PleaTex::Node::Close->new(list => "alpha");
    } elsif (/^\s*\*\s*$/) {
      $flush->(); $had_item = 0;
      push @doc, PleaTex::Node::Close->new(list => "bullet");
    } elsif (/^---+$/) {
      $flush->(); $had_item = 0;
      push @doc, PleaTex::Node::Command->new(name => "doublespacing");
    } elsif (/^##\s+(.+)$/) {
      $flush->(); $had_item = 0;
      push @doc, PleaTex::Node::Heading->new(level => 2, text => $1);
    } elsif (/^#\s+(.+)$/) {
      $flush->(); $had_item = 0;
      push @doc, PleaTex::Node::Heading->new(level => 1, text => $1);
    } elsif (/^(\.)(\s*)(.+)$/) {
      _warn_item_spacing(\@warnings, $path, $line, $1, $2, \$had_item);
      $flush->(); $pending = "num"; push @buf, $3;
    } elsif (/^\s*(\*)(\s*)(.+)$/) {
      _warn_item_spacing(\@warnings, $path, $line, $1, $2, \$had_item);
      $flush->(); $pending = "bullet"; push @buf, $3;
    } elsif (/^(\))(\s*)(.+)$/) {
      _warn_item_spacing(\@warnings, $path, $line, $1, $2, \$had_item);
      $flush->(); $pending = "alpha"; push @buf, $3;
    } elsif (/^>\s*(.*)$/) {
      unless (defined $pending && $pending eq "blockquote") {
        $flush->(); $pending = "blockquote";
      }
      push @buf, $1;
    } else {
      push @buf, $_;
    }
  }
  $flush->();
  $self->{doc}      = \@doc;
  $self->{warnings} = \@warnings;
}

1;
