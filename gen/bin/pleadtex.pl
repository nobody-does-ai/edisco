#!/usr/bin/perl
# vim: ts=2 sw=2 ft=perl
eval 'exec perl -x -wS $0 ${1+"$@"}'
  if 0;
$|++;
use common::sense;
use autodie;
use Nobody::Util;
use Nobody::PP;
open(STDIN,"</dev/null");
our(@VERSION) = qw( 0 1 0 );
# Header installed by /opt/bin/mkperl
#!/usr/bin/env perl
use utf8;
use open ':std', ':encoding(UTF-8)';
my $in_bullet = 0;
my $in_num = 0;
my $in_alpha = 0;
my $final=0;
sub tex_escape {
    local ($_) = shift;
    s/\\/\\textbackslash\{\}/g;
    s/([&%\$#_\{\}])/\\$1/g;
    s/~/\\textasciitilde\{\}/g;
    s/\^/\\textasciicircum\{\}/g;
    return $_;
}
sub close_bullet {
  if ($in_bullet) {
    print "\\end{itemize}\n";
    $in_bullet=0;
  };
};
sub close_alpha {
  close_bullet;
  if ($in_alpha) {
    print "\\end{enumerate}\n";
    $in_alpha = 0;
  }
}

sub close_num {
  close_alpha();
  if ($in_num) {
    print "\\end{enumerate}\n";
    $in_num = 0;
  }
}
sub apply_watermark {
  unless ($final) {
    say for qw{
    };
  }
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
\usepackage{draftwatermark-2x}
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
my($preamble)=0;
for(keys @ARGV){
  last if($ARGV[$_] eq '--');
  ($_,$final)=(undef,1) if $ARGV[$_] eq '--final';
};
@ARGV=grep{defined}@ARGV;
@ARGV=glob("*.md") unless @ARGV;
my($OUT);
while (<>) {
  unless($preamble++) {
    say STDERR "PREAMBLE";
    $OUT="$ARGV";
    $OUT =~ s{md$}{tex};
    open(STDOUT,">",$OUT);
    say STDERR "OUT=$OUT";
    $OUT =~ s{tex$}{log};
    open(STDERR,"-|",qw(tee),$OUT);
    print_preamble();
  };
  chomp;
  s/\r//g;
  if (/^\s*$/) {
    close_alpha();
    print "\n";
  } elsif (/^---+$/) {
    say '\doublespacing';
#        close_num();
#        print "\\newpage\n";
  } elsif (/^##\s+(.+)$/) {
    close_num();
#        say '\needspace{\baselineskip}';
#        say '\bigskip';
    say '\textbf{',$1,'}';
#        say '\medskip';
#        print "\\begin{center}\\textbf{" . tex_escape($1) . "}\\end{center}\n";
  } elsif (/^#\s+(.+)$/) {
    close_num();
    print "\\textbf{" . tex_escape($1) . "}\n";
  } elsif (/^\.\s*(.+)$/) {
    close_alpha();
    if (!$in_num) {
      print "\\begin{enumerate}\n";
      $in_num = 1;
    }
    print "\\item " . tex_escape($1) . "\n";
  } elsif(/^\s*\*\s*(.+)$/) {
    if (!$in_bullet) {
      print "\\begin{itemize}\n";
      $in_bullet=1;
    };
    print "\\item " . tex_escape($1) . "\n";
  } elsif(/^\)\s*(.+)$/) {
    if (!$in_alpha) {
      print "\\begin{enumerate}\n";
      $in_alpha = 1;
    }
    print "\\item " . tex_escape($1) . "\n";
  } else {
    close_alpha();
    print tex_escape($_) . "\n";
  };
} continue {
  if (eof) {
    close_num();
    print "\\end{document}\n";

    $in_num = 0;
    $in_alpha = 0;
    $preamble = 0;
    open(STDOUT,">&STDERR");
  }
}
