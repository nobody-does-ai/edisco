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
  warn "HOW ODD!" if @_%2;
  my($hash)={ splice(@_) };
  if(exists($hash->{file})) {
    die "null!" unless defined($hash->{file});
  };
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
my sub unarr {
  my($val)=shift;
  if(ref($val)=='ARRAY'){
    @{$val};
  } else {
    $val;
  };
};
sub rows {
  my($self)=shift;
  unless(defined($self->{rows})) {
    my(@rows)=map { unarr($_) } @{Tsv::Util::rows_find(@{$self->word})};
    for(@rows) {
      if(ref($_)ne 'ARRAY') {
        $_=[$_];
      };
      $_=Tsv::Group->new({word=>$_});
    };
    for(@rows) {
      say ref;
    };
    $self->{rows}=\@rows;
  };
  return $self->{rows};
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
