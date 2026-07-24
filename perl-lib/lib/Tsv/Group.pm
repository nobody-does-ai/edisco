package Tsv::Group;
use common::sense;
use Tsv::Tsv;
use Tsv::Rect;
use Tsv::Util qw(tsv_parse);
use Nobody::Util;
our(@ISA)=qw(Tsv::Tsv);

sub new {
  die "!Tsv::Group" unless $_[0]->isa("Tsv::Group");
  my($class)=class(shift);
  if(!  safe_isa($class,'Tsv::Group') ) {
    die "usage: Tsv::Group::new( class hash ) (got: ".pp(@_).")" 
  };
  my($hash)=shift//{};
  die "not a hash" unless ref($hash)eq'HASH';
  for($hash->{file}){
    if(defined) {
      $_=path($_);
    } else {
      delete $hash->{file};
    };
  };
  my($word)=delete $hash->{word};
  my($self)=$class->SUPER::new($hash);
  $self->word($word);
  $self;
};
{
  my %word;
  sub word {
    my($self)=shift;
    die "usage: word() or word([words])" if @_>1;
    if(@_) {
      $word{$self}=shift;
    }
    $word{$self};
  };
};
sub file {
  my($file)=$_[0]->{file};
  die "no file" unless defined $file;
  $file;
};
sub line {
  my($line)=shift->{line};
  die "no lines" unless defined $line;
  $line;
};
sub text {
  my($self)=shift;
  my($words)=$self->word;
  my(@text)=map { $_->text } @$words;
  join(" ",@text);
};
sub rect {
  my($self)=shift;
  if(!defined($self->{rect})) {
    my($rect);
    my($words)=$self->word;
    if(scalar(@$words)) {
      $rect=$rect=$words->[0]->rect->clone();
      for my $word(@$words) {
        my($more)=$word->rect;
        eex($more,$rect,$rect->union($more));
        $rect->union($more);
        eex($rect);
      }
    };
    $rect //= Tsv::Rect->new({x1=>0,x2=>0,y1=>0,y2=>0});
    $self->{rect}=$rect;
  };
      
  $self->{rect};
};
1;
