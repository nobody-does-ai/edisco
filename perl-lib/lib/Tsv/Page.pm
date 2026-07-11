package Tsv::Page;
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
  die "!TsvFile" unless $_[0]->isa("Tsv::Page");
  my($class)=shift;
  my($hash)={ splice(@_) };
  my $self=$class->SUPER::new($hash);
  bless($self,$class);
  $self->load if defined $self->file;
  $self;
}
sub file {
  shift->{file};
};
use Carp::Always;
sub save {
  my($self)=shift;
  my($file)=$self->file;
  $file=shift if @_;
  $file=path($file);
  $file->move("$file.bak") if $file->exists;
  my($page)=TsvWord->new({rect=>$self->rect});
  eex($page);
};
sub load {
  my($self)=shift;
  my($file)=$self->file;
  @_=$file->lines;
  my(@w);
  my(@c);
  my($page)=$self->{page};
  my($y)=0;
  for(@_){
    $_=[split];
    if(@c) {
      $_={mesh(\@c,$_)};
      $_=TsvWord->new($_);
      next unless defined;
      $_->{page}//=$page;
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
  $self->word([ sort { 
        ($a->page <=> $b->page )
          or
        ($a->y1 <=> $b->y1) 
          or
        ($a->x1 <=> $b->x1)
      } grep { defined } @_ ]);
  $self;
};
sub rect {
  my($self)=$_[0];
  $self->{rect};
};
1;
