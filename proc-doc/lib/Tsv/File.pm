package Tsv::File;
use common::sense;
use Nobody::Util;
sub json;
use Nobody::JSON qw(json);
use Tsv::Group;
use List::Util qw(max mesh min);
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
  my(@rect);
  my(@c);
  for(@_){
    chomp;
    $_=[ /\t/ ? split(/\t/,$_,-1) : split ];
    if(@c) {
      $_={mesh(\@c,$_)};
      $_=TsvWord->new($_);
      next unless defined;
      if($_->level==1) {
        push(@rect,$_->rect);
      } elsif ($_->level==5) {
        push(@w,$_);
      };
    } else {
      @c=@$_;
    };
  };
  @_=@w;
  $self->word([ sort { $a->y1 <=> $b->y1 } grep { defined } @_ ]);
  $self->{rect}=rect_union(@rect ? @rect : map { $_->rect } @w);
  $self;
};
sub rect_union {
  my(@rect)=grep { defined } @_;
  return unless @rect;
  return TsvRect->new({
    left   => min(map { $_->x1 } @rect),
    top    => min(map { $_->y1 } @rect),
    right  => max(map { $_->x2 } @rect),
    bottom => max(map { $_->y2 } @rect),
  });
};
sub rect {
  my($self)=$_[0];
  $self->{rect};
};
1;
