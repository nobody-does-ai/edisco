package TsvDoc;
use common::sense;
use Nobody::Util;
use Tsv::Tsv;
our(@ISA)=qw(Tsv::Tsv);

sub new {
  my($class)=class(shift);
  my(%arg);
  my($self)=$class->SUPER::new(\%arg);
  $self;
};
sub page  {
  my($self)=shift;
  my($page)=shift;
  my($pages)=$self->{pages};
  eex($pages);
};
sub key   { $_[0]->{key} };
sub pages { $_[0]->{pages} };
1;
