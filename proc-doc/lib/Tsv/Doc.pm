package Tsv::Doc;
# vim: ts=2 sw=2 ft=perl
use common::sense;
use bytes ();
use Compress::Zlib qw(Z_BEST_COMPRESSION Z_FINISH deflateInit);
use Exporter qw(import);
use Nobody::Util;
use GD::Image;
use List::Util qw(max);
use Path::Tiny;
use Tsv::Draw qw(draw_tsv_centered tsv);

our @EXPORT_OK = qw(
  combine_tsv_files
  stems
  default_stem
  default_tsv_files
  draw_tsv_png
  png_to_pdf
  resolve_tsv
  roundtrip
);

my @required = qw(level page_num left top width height);

sub new {
  my($class,$key,$pages)=@_;
  return bless({ key=>$key, pages=>$pages },ref($class)||$class);
}

sub key   { $_[0]->{key} }
sub pages { $_[0]->{pages} }
sub page  { $_[0]->{pages} }

sub resolve_tsv {
  my($file)=@_;
  my($p)=path($file);
  return $p if $p->is_file;
  my($base)=$p->basename;
  $base .= ".000" unless $base =~ /-\d\d\d/i;
  $base .= ".tsv" unless $base =~ /\.tsv\z/i;
  my($candidate)=path("tsv",$base);
  return $candidate if $candidate->is_file;
  die "cannot find tsv file '$file'\n";
}

sub default_tsv_files {
  my (@tsvs)=glob("tsv/*-[0-9][0-9][0-9].tsv");
  for(@tsvs) {
    $_=undef unless s{-\d\d\d[.]tsv$}{};
  };
  grep { defined } @tsvs ;
}

sub stems {
}

sub split_tsv_line {
  my($line)=@_;
  chomp($line);
  $line =~ s/\r\z//;
  return [ split(/\t/,$line,-1) ];
}

sub column_index {
  my($header,$file)=@_;
  my(%idx);
  for(my $i=0;$i<@$header;$i++) {
    die "$file: duplicate TSV column '$header->[$i]'\n" if exists $idx{$header->[$i]};
    $idx{$header->[$i]}=$i;
  };
  for my $name(@required) {
    die "$file: missing TSV column '$name'\n" unless exists $idx{$name};
  };
  return \%idx;
}

sub read_tsv_rows {
  my($file)=@_;
  $file=resolve_tsv($file);
  open(my $fh,"<",$file) or die "$file: $!\n";
  my(@row)=map { split_tsv_line($_) } <$fh>;
  close($fh) or die "$file: $!\n";
  die "$file: empty TSV\n" unless @row;
  my($header)=shift(@row);
  my($idx)=column_index($header,$file);
  my($size)=page_size(\@row,$idx,$file);
  return {
    file=>$file,
    header=>$header,
    idx=>$idx,
    row=>\@row,
    width=>$size->{width},
    height=>$size->{height},
  };
}

sub number {
  return defined($_[0]) && $_[0] =~ /\A-?(?:\d+(?:\.\d*)?|\.\d+)\z/;
}

sub numeric {
  my($value,$file,$name)=@_;
  die "$file: non-numeric $name '$value'\n" unless number($value);
  return 0+$value;
}

sub page_size {
  my($row,$idx,$file)=@_;
  my($width,$height)=(0,0);
  my($found_page)=0;
  for my $r(@$row) {
    next unless @$r;
    next unless defined($r->[$idx->{level}]) && $r->[$idx->{level}] == 1;
    my($left)=numeric($r->[$idx->{left}],$file,"left");
    my($top)=numeric($r->[$idx->{top}],$file,"top");
    my($w)=numeric($r->[$idx->{width}],$file,"width");
    my($h)=numeric($r->[$idx->{height}],$file,"height");
    $width=max($width,$left+$w);
    $height=max($height,$top+$h);
    $found_page=1;
  };
  unless($found_page) {
    for my $r(@$row) {
      next unless @$r;
      next unless number($r->[$idx->{left}]) && number($r->[$idx->{top}]);
      next unless number($r->[$idx->{width}]) && number($r->[$idx->{height}]);
      $width=max($width,$r->[$idx->{left}]+$r->[$idx->{width}]);
      $height=max($height,$r->[$idx->{top}]+$r->[$idx->{height}]);
    };
  };
  die "$file: cannot determine page size\n" unless $width > 0 && $height > 0;
  return { width=>$width, height=>$height };
}

sub format_number {
  my($n)=@_;
  return int($n) if int($n)==$n;
  return 0+$n;
}

sub same_header {
  my($a,$b)=@_;
  return join("\t",@$a) eq join("\t",@$b);
}

sub offset_row {
  my($row,$idx,$page_num,$yoff)=@_;
  my(@out)=@$row;
  $out[$idx->{page_num}]=$page_num;
  if(number($out[$idx->{top}])) {
    $out[$idx->{top}]=format_number($out[$idx->{top}]+$yoff);
  };
  return \@out;
}

sub combine_tsv_files {
  my($files,%opt)=(ref($_[0])eq'ARRAY')?(shift,@_):[splice @_];
  
  die "combine_tsv_files wants an array ref\n" unless ref($files) eq 'ARRAY';
  my(@file)=map { resolve_tsv($_) } @$files;
  die "no tsv files\n" unless @file;
  my($gap)=$opt{gap} // 0;
  die "gap must be >= 0\n" unless number($gap) && $gap >= 0;
  my(@tsv)=map { read_tsv_rows($_) } @file;
  my($header)=$tsv[0]{header};
  for my $tsv(@tsv) {
    die "$tsv->{file}: TSV header differs from $tsv[0]{file}\n"
      unless same_header($header,$tsv->{header});
  };

  my(@line)=join("\t",@$header);
  my($yoff,$page_num,$width,$height)=(0,1,0,0);
  for my $tsv(@tsv) {
    for my $row(@{$tsv->{row}}) {
      push(@line,join("\t",@{offset_row($row,$tsv->{idx},$page_num,$yoff)}));
    };
    $width=max($width,$tsv->{width});
    $height=$yoff+$tsv->{height};
    $yoff += $tsv->{height}+$gap;
    $page_num++;
  };
  my($text)=join("",map { "$_\n" } @line);
  my($meta)={
    files=>\@file,
    pages=>scalar(@file),
    width=>$width,
    height=>$height,
    gap=>$gap,
  };
  if(defined $opt{out}) {
    my($out)=path($opt{out});
    $out->parent->mkpath;
    $out->spew_raw($text);
    return wantarray ? ($out,$meta) : $out;
  };
  return wantarray ? ($text,$meta) : $text;
}

sub draw_tsv_png {
  my($tsv_file,%opt)=@_;
  my($out)=defined($opt{out}) ? path($opt{out}) : path("png",path($tsv_file)->basename(".tsv").".png");
  my($img,$meta)=draw_tsv_centered(
    tsv(path($tsv_file)),
    debug_boxes=>$opt{debug_boxes},
    font_dir=>$opt{font_dir},
    scale=>$opt{scale},
  );
  $out->parent->mkpath;
  $out->spew_raw($img->png);
  $meta->{width}=$img->width;
  $meta->{height}=$img->height;
  return wantarray ? ($out,$meta) : $out;
}

sub png_to_pdf {
  my($png,$out,%opt)=@_;
  $png=path($png);
  $out=path($out);
  die "$png does not exist\n" unless $png->is_file;
  $out->parent->mkpath;
  png_to_pdf_perl($png,$out,%opt);
  return wantarray ? ($out,{ command=>["perl"] }) : $out;
}

sub png_to_pdf_perl {
  my($png,$out,%opt)=@_;
  my($img)=GD::Image->newFromPng("$png",1);
  die "cannot read png '$png'\n" unless $img;
  my($w,$h)=($img->width,$img->height);
  my($dpi)=$opt{dpi} // 96;
  die "dpi must be > 0\n" unless $dpi > 0;
  my($pt_per_px)=72/$dpi;
  my($wpt,$hpt)=map { pdf_number($_*$pt_per_px) } ($w,$h);
  my($image)=flate_rgb_image($img);
  my($content)="q\n$wpt 0 0 $hpt 0 0 cm\n/Im1 Do\nQ\n";
  my(@obj);
  $obj[1]="<< /Type /Catalog /Pages 2 0 R >>";
  $obj[2]="<< /Type /Pages /Kids [3 0 R] /Count 1 >>";
  $obj[3]=join("",
    "<< /Type /Page /Parent 2 0 R ",
    "/MediaBox [0 0 $wpt $hpt] ",
    "/Resources << /XObject << /Im1 4 0 R >> >> ",
    "/Contents 5 0 R >>",
  );
  $obj[4]=join("",
    "<< /Type /XObject /Subtype /Image ",
    "/Width $w /Height $h ",
    "/ColorSpace /DeviceRGB /BitsPerComponent 8 ",
    "/Filter /FlateDecode /Length ", bytes::length($image), " >>\n",
    "stream\n$image\nendstream",
  );
  $obj[5]=join("",
    "<< /Length ", bytes::length($content), " >>\n",
    "stream\n$content\nendstream",
  );
  $out->spew_raw(pdf_document(@obj));
  return $out;
}

sub flate_rgb_image {
  my($img)=@_;
  my($def)=deflateInit(-Level=>Z_BEST_COMPRESSION);
  die "cannot initialize deflate\n" unless $def;
  my($out)="";
  for(my $y=0;$y<$img->height;$y++) {
    my($row)="";
    for(my $x=0;$x<$img->width;$x++) {
      my(@rgb)=$img->rgb($img->getPixel($x,$y));
      $row .= pack("C3",@rgb[0,1,2]);
    };
    my($part,$status)=$def->deflate($row);
    die "deflate failed\n" unless defined $part;
    $out .= $part;
  };
  my($tail,$status)=$def->flush(Z_FINISH);
  die "deflate flush failed\n" unless defined $tail;
  return $out.$tail;
}

sub pdf_number {
  my($n)=@_;
  return int($n) if int($n)==$n;
  $n=sprintf("%.6f",$n);
  $n =~ s/0+\z//;
  $n =~ s/\.\z//;
  return $n;
}

sub pdf_document {
  my(@obj)=@_;
  my($pdf)="%PDF-1.3\n%\xE2\xE3\xCF\xD3\n";
  my(@offset);
  for(my $i=1;$i<@obj;$i++) {
    $offset[$i]=bytes::length($pdf);
    $pdf .= "$i 0 obj\n$obj[$i]\nendobj\n";
  };
  my($xref)=bytes::length($pdf);
  $pdf .= "xref\n0 ".scalar(@obj)."\n";
  $pdf .= "0000000000 65535 f \n";
  for(my $i=1;$i<@obj;$i++) {
    $pdf .= sprintf("%010d 00000 n \n",$offset[$i]);
  };
  $pdf .= join("",
    "trailer\n",
    "<< /Size ", scalar(@obj), " /Root 1 0 R >>\n",
    "startxref\n",
    "$xref\n",
    "%%EOF\n",
  );
  return $pdf;
}

sub roundtrip {
  my($files,%opt)=@_;
  die "roundtrip wants an array ref\n" unless ref($files) eq 'ARRAY';
  my(@file)=map { resolve_tsv($_) } @$files;
  die "no tsv files\n" unless @file;
  my($stem)=$opt{stem} // default_stem(@file);
  my($tsv_out)=path($opt{tsv} // path("tsv","$stem.tsv"));
  my($png_out)=path($opt{png} // path("png","$stem.png"));
  my($pdf_out)=path($opt{pdf} // "$stem.pdf");
  my($tsv,$combine_meta)=combine_tsv_files(
    \@file,
    out=>$tsv_out,
    gap=>$opt{gap},
  );
  my($png,$draw_meta)=draw_tsv_png(
    $tsv,
    out=>$png_out,
    font_dir=>$opt{font_dir},
    debug_boxes=>$opt{debug_boxes},
    scale=>$opt{scale},
  );
  my($pdf,$pdf_meta)=png_to_pdf($png,$pdf_out);
  return {
    tsv=>$tsv,
    png=>$png,
    pdf=>$pdf,
    combine=>$combine_meta,
    draw=>$draw_meta,
    pdf_meta=>$pdf_meta,
  };
}

package TsvDoc;
our @ISA = qw(Tsv::Doc);

1;
