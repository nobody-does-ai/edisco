package PleaTex::Node;
use Nobody::Util;

sub new {
  my ($class, %args) = @_;
  bless \%args, $class;
}

package PleaTex::Node::Blank;
our @ISA = ('PleaTex::Node');

package PleaTex::Node::Paragraph;
our @ISA = ('PleaTex::Node');
sub text { $_[0]{text} }

package PleaTex::Node::Item;
our @ISA = ('PleaTex::Node');
sub text { $_[0]{text} }
sub list { $_[0]{list} }

package PleaTex::Node::Heading;
our @ISA = ('PleaTex::Node');
sub text  { $_[0]{text}  }
sub level { $_[0]{level} }

package PleaTex::Node::Blockquote;
our @ISA = ('PleaTex::Node');
sub text { $_[0]{text} }

package PleaTex::Node::Close;
our @ISA = ('PleaTex::Node');
sub list { $_[0]{list} }

package PleaTex::Node::Command;
our @ISA = ('PleaTex::Node');
sub name { $_[0]{name} }

1;
