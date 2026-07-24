package Tsv::Tsv;
use Tsv::Rect;
use Nobody::Util;
#    BEGIN {
#      for(qw(x1 x2 y1 y2 dx dy cx xy)){
#        eex($_);
#        *{$_}=sub {
#          my($self)=shift;
#          my($rect)=$self->rect;
#          $rect->$_;
#        };
#      };
#    };
use Nobody::Util qw(sum);
use common::sense;
use Tsv::Word;
our(@ISA)=qw();
our($DEBUG)=0;
my(%word);
sub new {
  my($c,$s)=shift;
  if(ref($c)){
    ($c,$s)=(ref($c),{%$s});
  } else {
    $s={};
  };
  our(%arg);
  local(*arg)=$s;
  while(@_){
    if(ref($_[0]) eq 'HASH'){
      unshift(@_, map { %$_ } shift);
    } elsif (ref($_[0])) {
    } else {
      my($key,$val)=(shift,shift);
      $arg{$key}=$val;
    };
  };
  bless($s,$c);
  $s;
};
sub y2 {
  my($self)=shift;
  my($rect)=$self->rect;
  $rect->y2();
};
sub y1 {
  my($self)=shift;
  my($rect)=$self->rect;
  $rect->y1();
};
sub x2 {
  my($self)=shift;
  my($rect)=$self->rect;
  $rect->x2();
};
sub x1 {
  my($self)=shift;
  my($rect)=$self->rect;
  $rect->x1();
};
sub TO_JSON {
  return { class=>ref($_[0]), map { $_=>$_[0]->$_() } $_[0]->keys };
};
1;
