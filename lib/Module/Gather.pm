use File::stat qw( :FIELDS );
use Nobody::Util qw(!any);
END {
  stat(".");
  my($dst)=path("gather")->mkdir;
  for my $key(keys %INC) {
    for( $INC{$key} ) {
      my($src)=path($_);
      $src->copy($dst->child($key)->touchpath); 
    };
  };
};
1;
