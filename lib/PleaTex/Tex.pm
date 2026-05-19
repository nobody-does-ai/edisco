package PleaTex::Tex;
use Nobody::Util;

my $PREAMBLE = q{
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

sub new {
  my ($class, %args) = @_;
  bless { final => $args{final} // 0, stack => [], out => [] }, $class;
}

sub render {
  my ($self, $doc) = @_;
  $self->{out}   = [];
  $self->{stack} = [];
  $self->_app($PREAMBLE, "\n");
  for my $node (@$doc) {
    (my $type = ref $node) =~ s/.*:://;
    my $method = "render_" . lc($type);
    $self->$method($node);
  }
  $self->_close_all;
  $self->_app("\\end{document}\n");
  return join("", @{$self->{out}});
}

sub tex_escape {
  local ($_) = $_[1];
  s/\\/\\textbackslash{}/g;
  s/([&%\$#_{}])/\\$1/g;
  s/~/\\textasciitilde{}/g;
  s/\^/\\textasciicircum{}/g;
  return $_;
}

sub _app { push @{$_[0]{out}}, @_[1..$#_] }

sub _open_env {
  my ($self, $type) = @_;
  my $env = $type eq "bullet" ? "itemize" : "enumerate";
  $self->_app("\\begin{$env}\n");
  push @{$self->{stack}}, $type;
}

sub _close_top {
  my ($self) = @_;
  my $type = pop @{$self->{stack}};
  my $env  = $type eq "bullet" ? "itemize" : "enumerate";
  $self->_app("\\end{$env}\n");
  return $type;
}

sub _close_to {
  my ($self, $type) = @_;
  while (@{$self->{stack}}) {
    last if $self->_close_top eq $type;
  }
}

sub _close_all {
  my ($self) = @_;
  $self->_close_top while @{$self->{stack}};
}

sub render_blank     { $_[0]->_app("\n") }

sub render_paragraph {
  my ($self, $node) = @_;
  $self->_app($self->tex_escape($node->text) . "\n");
}

sub render_blockquote {
  my ($self, $node) = @_;
  $self->_app("\\begin{quote}\n", $self->tex_escape($node->text) . "\n", "\\end{quote}\n");
}

sub render_heading {
  my ($self, $node) = @_;
  $self->_close_all;
  $self->_app("\\textbf{" . $self->tex_escape($node->text) . "}\n");
}

sub render_item {
  my ($self, $node) = @_;
  my $type = $node->list;
  $self->_open_env($type) unless @{$self->{stack}} && $self->{stack}[-1] eq $type;
  $self->_app("\\item " . $self->tex_escape($node->text) . "\n");
}

sub render_close {
  my ($self, $node) = @_;
  $self->_close_to($node->list);
}

sub render_command {
  my ($self, $node) = @_;
  $self->_app("\\doublespacing\n") if $node->name eq "doublespacing";
}

1;
