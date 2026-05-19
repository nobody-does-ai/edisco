package PleaTex::Node;
use Nobody::Util;

sub new {
  my ($class, $self) = class(shift);
  bless { %$self, @_ }, $class;
}

package PleaTex::Node::Blank;
our @ISA = ('PleaTex::Node');

package PleaTex::Node::Paragraph;
our @ISA = ('PleaTex::Node');
sub text { $_[0]{text} }

package PleaTex::Node::List;
our @ISA = ('PleaTex::Node');
sub type  { $_[0]{type}  }
sub items { $_[0]{items} }

package PleaTex::Node::Item;
our @ISA = ('PleaTex::Node');
sub text { $_[0]{text} }
sub list { $_[0]{list} }
sub blocks { $_[0]{blocks} || [] }

package PleaTex::Node::Heading;
our @ISA = ('PleaTex::Node');
sub text  { $_[0]{text}  }
sub level { $_[0]{level} }

package PleaTex::Node::Blockquote;
our @ISA = ('PleaTex::Node');
sub text { $_[0]{text} }

package PleaTex::Node::Command;
our @ISA = ('PleaTex::Node');
sub name { $_[0]{name} }

1;
