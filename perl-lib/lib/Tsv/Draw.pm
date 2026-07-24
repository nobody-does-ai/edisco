package Tsv::Draw;
# vim: ts=2 sw=2 ft=perl
use common::sense;
use autodie;
use Exporter qw(import);
use FindBin qw($Bin);
use GD;
use GD::Image;
use Nobody::Util;
use Path::Tiny;
use Tsv::Util;
use Tsv::Page;
our @EXPORT_OK = qw(
  draw_tsv_centered
  font_for_tsv
  tsv
  tsv_words
  tsv_aspect
);

sub tsv {
  my($tsv)=@_;
  die "NO ARRAYS TO tsv()" if ref($tsv)eq'ARRAY';
  die "tsv not defined" unless defined $tsv;
  $tsv=path($tsv) unless ref($tsv);
  if(safe_isa($tsv,'Path::Tiny')) {
    $tsv=Tsv::Page->new(file=>$tsv);
  };
  die "fuck" unless blessed($tsv) && $tsv->can("word") && $tsv->can("rect");
  return $tsv;
}

sub tsv_words {
  die "tsv not defined" unless defined $_[0];
  die "NO ARRAYS TO TSV_WORDS" if ref($_[0]) eq 'ARRAY';
  my($tsv)=tsv(shift);
  if(ref($tsv)eq'ARRAY') {
    return @$tsv;
  } else {
    return grep { 
      defined($_) && defined($_->text) && $_->text =~ /\S/ 
    } @{$tsv->word};
  }
}


sub text_chars {
  my($text)=@_;
  $text //= "";
  $text =~ s/\s+//g;
  return length($text);
}

sub tsv_aspect {
  my($tsv)=shift;
  die "TSV to tsv_aspect" unless safe_isa($tsv,"Tsv::Page");
  my @w=tsv_words($tsv);
  my($num,$den)=(0,0);
  for my $w(@w) {
    say $w->text;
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
  my($tsv,$limit)=shift;
  $limit=shift;
  $limit //= 300;
  my($sample)="";
  my(@w)=tsv_words($tsv);
  for my $w(@w) {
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
  my($tsv,%opt)=shift;
  die "NO ARRAYS TO tsv()" if ref($tsv)eq'ARRAY';
  %opt=splice(@_);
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
sub draw_tsv_centered {
  my($tsv)=tsv(shift);
  die "non-tsv to traw_tsv_contered" unless safe_isa($tsv,"Tsv::Page");
  my(%opt)=splice(@_);
  my($rect)=$tsv->rect;
  die "!rect" unless $rect;
  my($x2)=max(int($rect->x2+0.5),1);
  my($y2)=max(int($rect->y2+0.5),1);
  my($img)=GD::Image->new($x2,$y2);
  my($deb)=0;
  my($bg)=$img->colorAllocate(255/2,255/2,255/2);
  my(@deb)={
    $img->colorAllocate(255,255,255/8*7),
    $img->colorAllocate(    255,255/8*7,255),
    $img->colorAllocate(        255/8*7,255,255),
  };
  $img->filledRectangle(0,0,$img->width,$img->height,$bg);
  my($fg)=$img->colorAllocate(255,255,255);
  my($debug)=$img->colorAllocate(255,0,0);
  my($font)=$opt{font} // font_for_tsv($tsv,%opt);
  my(@r)=@{$tsv->rows};
  for my $r(@r) {
    my($w)=$r;
    $img->filledRectangle($w->x1,$w->y1,$w->x2,$w->y2,$debug);
    draw_text_centered($img,$w->rect,$w->text,%opt,font=>$font,color=>$fg);
  };
  return wantarray ? ($img,{ font=>$font, aspect=>tsv_aspect($tsv) }) : $img;
}

1;
