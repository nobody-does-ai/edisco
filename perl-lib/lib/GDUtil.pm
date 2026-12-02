package GDUtil;
use Nobody::Util;
use Nobody::PP;
use GD::Image;
use strict;
our(@EXPORT);
BEGIN {
  (@EXPORT)=qw( slice extract_slice stack_slices square side_by_side );
};
require Exporter;
sub import {
  goto \&Exporter::import;
};
sub slice {
  my ($im, $c, $y1, $y2) = @_;
  die "slice_y: empty slice (y1=$y1 y2=$y2)" unless $y2>$y1;
  my($w)=$im->width;
  my($h)=($y2-$y1);
  
  my $r = GD::Image->new($w,$h,1);
  $r->copy($im,0,0,0,$y1,$w,$h);
  return $r;
}
sub side_by_side {
  shift if($_[0]eq'GDUtil');
  die "usage: side_by_side(\$img1,\$img2)" unless @_==2;
  my($lhs,$rhs)=(shift,shift);
  my($lh,$rh)=map { $_->height } ($lhs,$rhs);
  my($lw,$rw)=map { $_->width } ($lhs,$rhs);
  my($res)=GD::Image->newTrueColor($lw+$rw,max($lh,$rh));
  eex( $res->height, $lh, $rh );
  eex( $res->width, $lw, $rw );
  $res->copy($lhs, 0,   0, 0, 0, $lw, $lh);
  $res->copy($rhs, $lw, 0, 0, 0, $rw, $rh);
  $res;
};
#    sub extract_slice {
#      my ($img, $start_y, $height) = @_;
#      my ($w, $full_h) = $img->getBounds;
#    
#      # Bounds check
#      $height = $full_h-$start_y if $start_y + $height > $full_h;
#    
#      my $slice = GD::Image->new($w, $height, 1);  # truecolor for quality
#    
#      # Copy the band (full width, from start_y to start_y+height)
#      $slice->copy($img, 0, 0, 0, $start_y, $w, $height);
#    
#      return $slice;
#    }
sub fromData {
  my($data)=shift;
  return GD::Image->new($data);
};
sub GD::Image::selfpp {
  join("","img",pp($_[0]->width, $_[0]->height),);
};
use GD::Simple;
sub square {
  my($w)=shift;
  my($img)=GD::Image->new($w,$w);
  $img->rectangle(0,0,10,10,0xff0000);
  $img;
};
sub scale {
  my($img,$mx,$my)=@_;
  die "usage: scalar(img,x-factor [,y-factor])" unless defined $mx;
  $my=$mx unless defined $my;
  eex({mx=>$mx,my=>$my});
  my($h,$w)=$img->getBounds();
  my($res)=GD::Image->newTrueColor($h*$my,$w*$mx);
  ($h,$w)=$res->getBounds();
  $res->copyResampled($img,
    0,0,
    0,0,
    $w*$mx, $h*$my,
    $w, $h
  );
  return $res;
};
sub stack_slices {
  local (@_) = @_;
  die "stack_slices: need at least one slice" unless @_;
  my($dx,$dy)=(0,0);
  my($sx,$sy)=(0,0);
  my $w = max(map{$_->width}@_);
  my $h = 3601;
  push(@_,undef);
  while($h>3600){
    pop(@_);
    $h = sum(map{$_->height}@_);
  };
  my $r = GD::Image->new($w, $h, 1);
  my ($col)=$r->colorAllocate(255,255,255);
  my $y = 0;
  for(@_) {
    say $y;
    $r->copy( $_,  0,$y,   0,0,   $_->width,$_->height);
    $y+=$_->height;
  };
  say $y;
  return $r;
}
1;
