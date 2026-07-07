package Tsv::Tsv;
use Tsv::Rect;
for(qw(x1 x2 y1 y2 dx dy cx xy)){
  *{$_}=TsvRect->can($_);
};
use Nobody::Util;
use Nobody::Util qw(sum);
use common::sense;
use Tsv::Word;
our(@ISA)=qw();
our($DEBUG)=0;
my(%word);
our($s,$c);
sub new {
  my($c,$s)=@_;
  ($s,$c)=ref($c)?({%$c},ref$c):($s//{},$c);
  bless($s,$c);
  $s;
};
sub TO_JSON {
  return { class=>ref($_[0]), map { $_=>$_[0]->$_() } $_[0]->keys };
};
1;
