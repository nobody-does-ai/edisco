package Tsv::Draw;
# vim: ts=2 sw=2 ft=perl
use common::sense;
use autodie;
use Exporter qw(import);
use FindBin qw($Bin);
use GD;
use GD::Image;
use List::Util qw(max min);
use Nobody::Util;
use Path::Tiny;
use Scalar::Util qw(blessed);
use Tsv::File;
use Tsv::Rect;

our @EXPORT_OK = qw(
  draw_tsv_centered
  font_for_tsv
  tsv
  tsv_words
);

sub tsv {
  my($tsv)=@_;
  return $tsv if blessed($tsv) && $tsv->can("word") && $tsv->can("rect");
  return Tsv::File->new(path($tsv));
}

sub tsv_words {
  my($tsv)=tsv(shift);
  return grep { defined($_) && defined($_->text) && $_->text =~ /\S/ } @{$tsv->word};
}

sub text_chars {
  my($text)=@_;
  $text //= "";
  $text =~ s/\s+//g;
  return length($text);
}

sub tsv_aspect {
  my($tsv)=@_;
  my($num,$den)=(0,0);
  for my $w(tsv_words($tsv)) {
    my($chars)=text_chars($w->text);
    my($rect)=$w->rect;
    next unless $chars && $rect->dx > 0 && $rect->dy > 0;
    $num += $rect->dx;
    $den += $chars * $rect->dy;
  };
  die "no usable words for aspect ratio" unless $den;
  return $num/$den;
}

sub tsv_sample_text {
  my($tsv,$limit)=@_;
  $limit //= 300;
  my($sample)="";
  for my $w(tsv_words($tsv)) {
    next unless text_chars($w->text);
    $sample .= $w->text;
    last if length($sample) >= $limit;
  };
  $sample =~ s/\s+//g;
  $sample ||= "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789";
  return substr($sample,0,$limit);
}

sub font_files {
  my($dir)=@_;
  my(@dir)=defined($dir) ? ($dir) : (
    path($Bin)->parent->child("fon"),
    qw(
      /usr/share/fonts/truetype/dejavu
      /usr/share/fonts/truetype/liberation2
      /usr/share/fonts/truetype/freefont
      /usr/share/fonts/opentype
    ),
  );
  my(%seen,@font);
  for my $dir(@dir) {
    for my $file($dir,glob("$dir/*"),glob("$dir/*/*")) {
      next unless length($file) && -f $file && -r $file && $file =~ /\.(?:ttf|otf)\z/i;
      push(@font,$file) unless $seen{$file}++;
    };
  };
  return @font;
}

sub font_box {
  my($font,$pt,$text)=@_;
  return unless defined($font) && defined($text) && length($text);
  my(@box)=GD::Image->stringFT(0,$font,$pt,0,0,0,$text);
  return unless @box==8;
  my(@x)=@box[0,2,4,6];
  my(@y)=@box[1,3,5,7];
  my($x1,$x2)=(min(@x),max(@x));
  my($y1,$y2)=(min(@y),max(@y));
  return {
    box=>\@box,
    x1=>$x1, y1=>$y1,
    x2=>$x2, y2=>$y2,
    dx=>$x2-$x1,
    dy=>$y2-$y1,
  };
}

sub font_aspect {
  my($font,$sample,$pt)=@_;
  $pt //= 100;
  my($chars)=text_chars($sample);
  return unless $chars;
  my($box)=font_box($font,$pt,$sample);
  return unless $box && $box->{dx} > 0 && $box->{dy} > 0;
  return $box->{dx}/($chars*$box->{dy});
}

sub font_for_tsv {
  my($tsv,%opt)=@_;
  $tsv=tsv($tsv);
  my($target)=$opt{aspect} // tsv_aspect($tsv);
  my($sample)=$opt{sample} // tsv_sample_text($tsv,$opt{sample_size});
  my(@font)=defined($opt{fonts}) ? @{$opt{fonts}} : font_files($opt{font_dir});
  my($best);
  for my $font(@font) {
    my($aspect)=font_aspect($font,$sample,$opt{point_size});
    next unless defined $aspect;
    my($score)=abs($aspect-$target);
    if(!defined($best) || $score < $best->{score}) {
      $best={
        font=>$font,
        aspect=>$aspect,
        target=>$target,
        score=>$score,
      };
    };
  };
  die "no usable font found in ".($opt{font_dir}//"fon")."\n" unless $best;
  return wantarray ? ($best->{font},$best) : $best->{font};
}

sub fit_point_size {
  my($font,$text,$dx,$dy,%opt)=@_;
  my($box)=font_box($font,$opt{probe_size}//100,$text);
  return unless $box && $box->{dx} > 0 && $box->{dy} > 0;
  my($scale)=min($dx/$box->{dx},$dy/$box->{dy});
  return max($opt{min_size}//1,$scale*($opt{probe_size}//100)*($opt{fit}//0.98));
}

sub draw_text_centered {
  my($img,$rect,$text,%opt)=@_;
  return unless defined($text) && $text =~ /\S/;
  my($font)=$opt{font} // die "font required";
  my($color)=$opt{color} // die "color required";
  my($pad)=$opt{pad} // 0;
  my($dx)=max(1,$rect->dx - 2*$pad);
  my($dy)=max(1,$rect->dy - 2*$pad);
  my($pt)=$opt{point_size} // fit_point_size($font,$text,$dx,$dy,%opt);
  return unless defined $pt;
  my($box)=font_box($font,$pt,$text);
  return unless $box && $box->{dx} > 0 && $box->{dy} > 0;
  my($x)=int($rect->x1 + $pad + ($dx-$box->{dx})/2 - $box->{x1} + 0.5);
  my($y)=int($rect->y1 + $pad + ($dy-$box->{dy})/2 - $box->{y1} + 0.5);
  return $img->stringFT($color,$font,$pt,0,$x,$y,$text);
}

sub scaled_rect {
  my($rect,$scale)=@_;
  return $rect if !defined($scale) || $scale==1;
  return TsvRect->new({
    x1=>$rect->x1*$scale,
    y1=>$rect->y1*$scale,
    x2=>$rect->x2*$scale,
    y2=>$rect->y2*$scale,
  });
}

sub draw_tsv_centered {
  my($tsv,%opt)=@_;
  $tsv=tsv($tsv);
  my($rect)=$tsv->rect;
  die "!$rect" unless $rect;
  my($scale)=$opt{scale} // 1;
  die "scale must be > 0\n" unless $scale > 0;
  my($draw_rect)=scaled_rect($rect,$scale);
  my($img)=GD::Image->new(max(1,int($draw_rect->x2+0.5)),max(1,int($draw_rect->y2+0.5)),1);
  my($bg)=$img->colorAllocate(@{$opt{background} // [255,255,255]});
  $img->filledRectangle(0,0,$img->width,$img->height,$bg);
  my($fg)=$img->colorAllocate(@{$opt{foreground} // [0,0,0]});
  my($debug)=$img->colorAllocate(255,0,0);
  my($font)=$opt{font} // font_for_tsv($tsv,%opt);
  for my $w(tsv_words($tsv)) {
    my($word_rect)=scaled_rect($w->rect,$scale);
    $img->rectangle($word_rect->x1,$word_rect->y1,$word_rect->x2,$word_rect->y2,$debug) if $opt{debug_boxes};
    draw_text_centered($img,$word_rect,$w->text,%opt,font=>$font,color=>$fg);
  };
  return wantarray ? ($img,{ font=>$font, aspect=>tsv_aspect($tsv) }) : $img;
}

1;
