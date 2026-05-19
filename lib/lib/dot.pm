package lib::dot;
use strict;
use warnings;
use Cwd qw(abs_path getcwd);
use Exporter qw(import);
use File::Spec;

our @EXPORT_OK = qw(find perl_lib apply);

sub _path_string {
  my ($path) = @_;
  return defined($path) ? "$path" : getcwd();
}

sub _start_dir {
  my ($path) = @_;
  $path = _path_string($path);
  $path = File::Spec->rel2abs($path);
  return -d $path ? $path : (File::Spec->splitpath($path))[1];
}

sub find {
  my ($start, $name) = @_;
  $name //= ".perl-lib";
  my $dir = _start_dir($start);
  while (1) {
    my $file = File::Spec->catfile($dir, $name);
    return $file if -e $file;
    my $parent = abs_path(File::Spec->catdir($dir, File::Spec->updir));
    last if !defined($parent) || $parent eq $dir;
    $dir = $parent;
  }
  return undef;
}

sub perl_lib {
  my ($start, $name) = @_;
  my $file = find($start, $name) or return;
  my (undef, $base_dir) = File::Spec->splitpath($file);
  if (-l $file || -d $file) {
    my $path = abs_path($file);
    return wantarray ? ($path) : [$path];
  }
  open(my $fh, "<", $file) or die "open $file: $!";
  my @lib;
  while (defined(my $line = <$fh>)) {
    chomp $line;
    $line =~ s/\r$//;
    $line =~ s/^\s+|\s+$//g;
    next if $line eq "" || $line =~ /^#/;
    my $path = File::Spec->file_name_is_absolute($line)
      ? $line
      : File::Spec->catdir($base_dir, $line);
    push @lib, $path;
  }
  return wantarray ? @lib : \@lib;
}

sub apply {
  my ($start, $name) = @_;
  my @lib = perl_lib($start, $name);
  unshift @INC, @lib;
  my @old = grep { length } split(/:/, $ENV{PERL5LIB} // "");
  $ENV{PERL5LIB} = join(":", @lib, @old);
  return wantarray ? @lib : \@lib;
}

1;
