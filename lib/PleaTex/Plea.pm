package PleaTex::Plea;
use Nobody::Util;

sub new {
  my($class,$self)=class(shift);
  $self=bless({},$class);
  $self->{path}=path(shift);
  $self->{doc}=[];
  $self->{stack}=[];
  $self->parse();
  $self;
};
sub paren {
  return ')';
};
sub parse {
  my($self)=shift;
  local(@_,$_)=$self->{path}->lines;
  while(@_){
    $_=shift;
    if() {
      $self->pop($_);
    } elsif( $_ eq '---' ) {
      $self->push( \"\\doublespacing" );
    } elsif (m{^##\s*(\S.*\S)$}) {
      $self->head($1);
    } elsif (m{^#\s*(\S.*\S)\s*$}) {
      $self->subhead($1);
    } else {
      $self->words([split]);
    };
};


sub tex_escape {
  my($self)=shift;
  local ($_) = shift;
  s/\\/\\textbackslash\{\}/g;
  s/([&%\$#_\{\}])/\\$1/g;
  s/~/\\textasciitilde\{\}/g;
  s/\^/\\textasciicircum\{\}/g;
  return $_;
}
#    sub close_bullet {
#      my($self)=shift;
#      if ($se) {
#        print "\\end{itemize}\n";
#        $in_bullet=0;
#      };
#    };
#    sub close_alpha {
#      close_bullet;
#      if ($in_alpha) {
#        print "\\end{enumerate}\n";
#        $in_alpha = 0;
#      }
#    }
#    sub close_num {
#      close_alpha();
#      if ($in_num) {
#        print "\\end{enumerate}\n";
#        $in_num = 0;
#      }
#    }
sub textbf {
  my($self)=shift;
  say '\textbf{',shift,'}';
};

sub print_preamble {
  say for q{
\documentclass[12pt]{article}
\usepackage[margin=1in]{geometry}
\usepackage{enumitem}
\usepackage{setspace}
\usepackage[T1]{fontenc}
\usepackage{newtxtext}
\usepackage{needspace}
\usepackage{xcolor}
\usepackage{draftwatermark}
\SetWatermarkText{\shortstack{DRAFT \\\\ DRAFT \\\\ DRAFT}}
\SetWatermarkAngle{90}
\SetWatermarkScale{1.5}
\SetWatermarkColor{red!20!white}

\setlength{\parindent}{0pt}
\setlength{\parskip}{0.7em}
\setlist[enumerate,1]{label=\arabic*.,leftmargin=0.45in}
\setlist[enumerate,2]{label=\alph*.,leftmargin=0.45in}

\begin{document}
};
#    \SetWatermarkScale{5.5}
};
sub textbf {
  say '\textbf{',shift,'}';
};

1;
