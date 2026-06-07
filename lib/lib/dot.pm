package lib::dot;
use Path::Tiny;
use feature 'say';

sub import {
  my($pkg,@x)=caller;
  my($dir)=path('foo')->absolute ;
  my($root)=path('/');
  local($,)=" -- ";
  my($done)=0;
  my($dot);
  while(!$done){
#        say STDERR "dir=$dir dot=$dot ($e)";
    if($root->relative($dir) eq "."){
      die "unable to find .perl-lib in any parent dir";
    } else {
      if (($dot=$dir->child(".perl-lib"))->exists){
        $dot=$dot->absolute->realpath->stringify;
        say eval 'use lib ($dot)';
        say $@ if $@;
        eval "use Nobody::Util;";
        die $@ if $@;
        return;
      };
    };
    $dir=$dir->parent;
  };
#      say STDERR "dir=$dir dot=$dot ($e)";
};
lib::dot->import;
1;
