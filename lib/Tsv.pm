package Tsv;
use TsvRect;
for(qw(x1 x2 y1 y2 dx dy cx xy)){
  *{$_}=TsvRect->can($_);
};
use Nobody::Util;
use Nobody::Util qw(sum);
use common::sense;
use TsvWord;
our(@ISA)=qw();
our($DEBUG)=0;
my(%word);
our($s,$c);
sub new {
  local($c,@_,$s)=@_;
  ($s,$c)=({%$c},ref$c) if ref $c;
  bless($self,$class);
  $self;
};
sub TO_JSON {
  return { class=>ref($_[0]), map { $_=>$_[0]->$_() } $_[0]->keys };
};
1;
