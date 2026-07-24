package Tsv::Rect;
use common::sense;
our(%key);
use Carp qw(carp cluck croak confess);
use Carp::Always;
use Exporter qw(import);
use Nobody::PP qw(loc);
use Nobody::Util;
our(@ISA)=qw(Tsv);
use common::sense;
our($DEBUG);
*DEBUG=\$Tsv::DEBUG;
our(@prim,%key,@head,%head);
our(%key);
BEGIN {
  @head=qw( top left width height );
  $_=1 for @head{+@head};
};
sub yc {
  my($self)=shift;
  if(@_) {
    my($yd)=($self->y2-$self->y1);
    my($yc)=shift;
    $self->y1($yc-$yd/2);
    $self->y2($yc-$yd/2);
    eex($self);
  };
  return int(($self->{y1}+$self->{y2})/2);
};
sub xc {
  my($self)=shift;
  if(@_) {
    my($xd)=($self->x2-$self->x1);
    my($xc)=shift;
    $self->x1($xc-$xd/2);
    $self->x2($xc+$xd/2);
    eex($self);
  };
  return int(($self->{x1}+$self->{x2})/2);
};
sub yd {
  my($self)=shift;
  die unless $self->isa("Tsv::Rect");
  if(@_){
    my($yc)=$self->yc;
    my($yd)=shift;
    $self->{y1}=$yc-$yd/2;
    $self->{y2}=$yc+$yd/2;
  };
  return $self->{y2}-$self->{y1};
};
sub xd {
  my($self)=shift;
  die unless $self->isa("Tsv::Rect");
  if(@_){
    my($xc)=$self->xc;
    my($xd)=shift;
    $self->x1($xc-$xd/2);
    $self->x2($xc+$xd/2);
  };
  return $self->{x2}-$self->{x1};
};
sub x1 {
  my($self)=shift;
  die "type=".ref($self) unless $self->isa("Tsv::Rect");
  $self->{x1}=shift if @_;
  return $self->{x1};
};
sub x2 {
  my($self)=shift;
  die unless $self->isa("Tsv::Rect");
  $self->{x2}=shift if @_;
  return $self->{x2};
};
sub y1 {
  my($self)=shift;
  die unless $self->isa("Tsv::Rect");
  $self->{y1}=shift if @_;
  return $self->{y1};
};
sub y2 {
  my($self)=shift;
  die unless $self->isa("Tsv::Rect");
  $self->{y2}=shift if @_;
  return $self->{y2};
};

BEGIN {
  @prim = ( "x1 l left", "x2 r right", "y1 t top", "y2 b bottom" );
  for(@prim) {
    my(@s)=split;
    my($s)=$s[0];
    for(@s) {
      $key{$_}=$s for@s;
    };
  };
  *l=\&x1; *left=\&x1;
  *r=\&x2; *right=\&x2;
  *t=\&y1; *top=\&y1;
  *b=\&y2; *bottom=\&y2;
};
our(%del);
BEGIN {
  %del=(
    xd=>[qw( x1 x2 )],
    yd=>[qw( y1 y2 )],
  );
  $key{$_}="xd" for qw( w width xd dx );
  $key{$_}="yd" for qw( h height yd dy );
  *dx=\&xd; *w=\&xd; *width=\&xd;
  *dy=\&yd; *h=\&yd; *height=\&yd;
};
{
  $key{$_}="xc" for qw( xc cx );
  *cx=\&xc;
  *cy=\&yc;
  $key{$_}="yc" for qw( yc cy );
};
our(%rect);
sub new {
  local(@_)=@_;
  my($class,$self)=shift;
  if(ref($class)){
    if(reftype($class) eq 'HASH') {
      ($class,$self)=map { ref($_), $_ } $class;
    } else {
      die "reftype($class) ne 'HASH'";
    };
  };
  die "usage: Tsv::Rect->new({})" unless (
    (@_==2 && $_[0]->isa("Tsv::Rect") && ref($_[1])eq'HASH')
      ||
    (@_%2)
  );
  my(%tmp);
  {
    local(*rect)=shift;
    for my $f(keys %rect) {
      my($t)=$key{$f};
      next unless length($t);
      $tmp{$t}=delete $rect{$f};
    };
  };
  if(defined($tmp{yc}) and defined($tmp{yd})) {
    my($yc,$yd)=map { $tmp{$_} } qw(yc yd);
    $tmp{y1}=$tmp{yc}-$tmp{yd}/2;
    $tmp{y2}=$tmp{y1}+$tmp{yd};
    delete $tmp{yc};
    delete $tmp{yd};
  };
  if(defined($tmp{xc}) and defined($tmp{xd})) {
    my($xc,$xd)=map { $tmp{$_} } qw(xc xd);
    $tmp{x1}=$tmp{xc}-$tmp{xd}/2;
    $tmp{x2}=$tmp{x1}+$tmp{xd};
    delete $tmp{xc};
    delete $tmp{xd};
  };
  for( [ qw(xd x1 x2) ], [ qw(yd y1 y2) ] ) {
    my($d,$a,$b)=@$_;
    if(defined($tmp{$d})){
      if(defined($tmp{$a})){
        $tmp{$b}=$tmp{$a}+delete $tmp{$d};
      } elsif(defined($tmp{$b})){
        $tmp{$a}=$tmp{$b}-delete $tmp{$d};
      } else {
        die pp(\%tmp);
      };
    };
  };
  my($self)={%tmp};
  bless($self,$class);
};
sub centered {
  my($self)=shift;
  my($gx,$gy)=(shift,shift);
  my(%r)=map { $_, $self->$_ } qw( x1 x2 y1 y2 );
  $r{x1}-=$gx;
  $r{x2}+=$gx;
  $r{y1}-=$gy;
  $r{y2}+=$gx;
  Tsv::Rect->new( \%r );
#      $xd+=$gx;
#      $yd+=$gy;
#      my($x1,$x2)=($xc-$xd,$xc+$xd);
#      my($y1,$y2)=($yc-$yd,$yc+$yd);
#      Tsv::Rect->new(x1=>$x1,x2=>$x2,y1=>$y1,y2=>$y2);
};
sub nsort {
  return sort { $a <=> $b } @_;
};
sub union {
  local(@_)=@_;
  my($self)=$_[0];
  shift unless ref($self);
  my(@v,@h);
  @_=map { $_->rect } @_;
  for(@_) {
    push(@h,$_->left,$_->right);
    push(@v,$_->top,$_->bottom);
  };
  @h=nsort(@h);
  @v=nsort(@v);
  return Tsv::Rect->new({ 
      left=>shift @h, top=>shift @v, right=>pop @h, bottom=>pop @v 
    });
};
sub clone {
  return class($_[0])->new({%{$_[0]}});
};
sub rect {
  return shift;
};
sub tostring {
  local(@_)=@_;
  my($self)=shift;
  for(@_){
    $_=[$_,$self->$_]
  };
  $_="";
  while(!ref($_[0])) {
    for(@$_) {
      push(@_,$_,$self->{$_});
    };
    push(@_,{shift,undef, shift,undef});
  };
};
sub horz {
  my($self)=shift;
  return ($self->top, $self->bottom);
};
sub vert {
  my($self)=shift;
  return ($self->left, $self->right);
};
sub lwth {
  my($self)=shift;
  return map { $_, $self->$_ } qw( left width top height );
};
sub ltrb {
  my($self)=shift;
  return map { $_, $self->$_ } qw( left top right bottom );
};
sub selfpp {
  my($self)=shift;
  return sprintf (
    "rect(ul=(%02d,%02d),c=(%02d,%02d),lr=(%02d,%02d),sz=[%02d,%02d])",
    map { $self->$_ } qw( x1 y1 xc yc x2 y2 dx dy )
  );
};
sub key {
  my($self)=shift;
  my($key)=shift;
  if(exists $key{$key}) {
    return $key{$key};
  };
  die "bad key: $key";
};
sub keys {
  return qw(x1 y1 x2 y2);
};
1;
