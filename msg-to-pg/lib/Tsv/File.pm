package Tsv::File;
use common::sense;
use Nobody::Util;
sub json;
use Nobody::JSON qw(json);
use Tsv::Group;
use List::Util qw(mesh);
use Path::Tiny;
our(@ISA)=qw(Tsv::Group);
use vars qw( $d $y $q $p $e );
use Tsv::Util;
use Tsv::Word;

our($file);
use Carp::Always;
sub new {
  die "!TsvFile" unless $_[0]->isa("Tsv::File");
  die "!Path::Tiny" unless $_[1]->isa("Path::Tiny");
  my($class)=shift;
  my($hash)={ file=>shift };
  my $self=$class->SUPER::new($hash);
  bless($self,$class);
  $self->load;
  $self;
}
sub file {
  shift->{file};
};
use Carp::Always;
sub load {
  my($self)=shift;
  my($file)=$self->file;
  @_=$file->lines;
  my(@w);
  my(@c);
  for(@_){
    $_=[split];
    if(@c) {
      $_={mesh(\@c,$_)};
      $_=TsvWord->new($_);
      next unless defined;
      if($_->level==1) {
        $self->{rect}=$_->rect;
      } elsif ($_->level==5) {
        push(@w,$_);
      };
    } else {
      @c=@$_;
    };
  };
  @_=@w;
  $self->word([ sort { $a->y1 <=> $b->y1 } grep { defined } @_ ]);
  $self;
};
sub rect {
  my($self)=$_[0];
  $self->{rect};
};
1;
