package Tsv::Face;
# vim: ts=2 sw=2 ft=perl
use common::sense;
use autodie;
use Exporter qw(import);
use File::Temp qw(tempdir);
use GD;
use GD::Image;
use Getopt::Long qw(GetOptionsFromArray);
use List::Util qw(max);
use Nobody::Util;
use Path::Tiny;
use Tsv::Draw qw(draw_tsv_centered tsv);
use Tsv::Util qw(pdf_to_png);

our @EXPORT_OK = qw(face_pdf main);

sub usage {
  return "usage: tsv-face [-o output.pdf] [--font-dir dir] [--debug-boxes] [--pagesize 11inx8.5in] file.tsv ...\n";
}

sub resolve_tsv {
  my($file)=@_;
  my($p)=path($file);
  return $p if $p->is_file;
  my($base)=$p->basename;
  $base .= ".tsv" unless $base =~ /\.tsv\z/i;
  my($candidate)=path("tsv",$base);
  return $candidate if $candidate->is_file;
  die "cannot find tsv file '$file'\n";
}

sub pdf_for_tsv {
  my($tsv_file)=@_;
  my($tsv)=path($tsv_file);
  return path("pdf",$tsv->basename(".tsv").".pdf");
}

sub png_for_pdf {
  my($pdf)=@_;
  my($png)=path("png",path($pdf)->basename(".pdf").".png");
  return $png if $png->exists;
  return pdf_to_png(path($pdf));
}

sub png_image {
  my($file)=@_;
  my($img)=GD::Image->newFromPng("$file",1);
  die "cannot read png '$file'\n" unless $img;
  return $img;
}

sub draw_face_image {
  my($tsv_file,%opt)=@_;
  my($pdf)=$opt{pdf} // pdf_for_tsv($tsv_file);
  die "$pdf does not exist for $tsv_file\n" unless -e $pdf;
  my($orig)=png_image(png_for_pdf($pdf));
  my($draw,$meta)=draw_tsv_centered(
    tsv(path($tsv_file)),
    debug_boxes=>$opt{debug_boxes},
    font_dir=>$opt{font_dir},
  );
  my($width)=$orig->width + $draw->width;
  my($height)=max($orig->height,$draw->height);
  my($canvas)=GD::Image->new($width,$height,1);
  my($white)=$canvas->colorAllocate(255,255,255);
  $canvas->filledRectangle(0,0,$width-1,$height-1,$white);
  my($orig_y)=int(($height-$orig->height)/2);
  my($draw_y)=int(($height-$draw->height)/2);
  $canvas->copy($orig,0,$orig_y,0,0,$orig->width,$orig->height);
  $canvas->copy($draw,$orig->width,$draw_y,0,0,$draw->width,$draw->height);
  return wantarray ? ($canvas,{ pdf=>$pdf, font=>$meta->{font} }) : $canvas;
}

sub face_pdf {
  my($files,%opt)=@_;
  die "face_pdf wants an array ref\n" unless ref($files) eq 'ARRAY';
  my(@files)=map { resolve_tsv($_) } @$files;
  die "no tsv files\n" unless @files;
  my($out)=path($opt{out} // "tsv-face.pdf");
  my($tmp)=tempdir("tsv-face-XXXXXX",TMPDIR=>1,CLEANUP=>!$opt{keep_tmp});
  my(@png);
  my($seq)=0;
  for my $file(@files) {
    my($img,$meta)=draw_face_image($file,%opt);
    my($png)=path($tmp,sprintf("%06d.png",$seq++));
    $png->spew_raw($img->png);
    push(@png,$png);
    say STDERR "$file -> $meta->{pdf} ($meta->{font})" if $opt{verbose};
  };
  $out->parent->mkpath;
  my(@cmd)=(
    "img2pdf",
    "--nodate",
    "--pagesize", $opt{pagesize} // "11inx8.5in",
    "--fit", "into",
    "--output", "$out",
    map { "$_" } @png,
  );
  system(@cmd);
  die "(@cmd) failed\n" if $?;
  say STDERR "tmp: $tmp" if $opt{keep_tmp};
  return $out;
}

sub main {
  my(@arg)=@_;
  my($out,$font_dir,$debug,$pagesize,$keep_tmp,$verbose);
  GetOptionsFromArray(
    \@arg,
    "o=s"=>\$out,
    "font-dir=s"=>\$font_dir,
    "debug-boxes!"=>\$debug,
    "pagesize=s"=>\$pagesize,
    "keep-tmp!"=>\$keep_tmp,
    "verbose!"=>\$verbose,
  ) or die usage();
  @arg=sort glob("tsv/*.tsv") unless @arg;
  face_pdf(
    \@arg,
    out=>$out,
    font_dir=>$font_dir,
    debug_boxes=>$debug,
    pagesize=>$pagesize,
    keep_tmp=>$keep_tmp,
    verbose=>$verbose,
  );
}

1;
