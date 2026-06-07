package Msg::Thread;
use common::sense;
use Nobody::Util;
use POSIX qw(strftime);
use Time::Piece;
use Msg::Msg ();
use Msg::Dir ();

require Exporter;
our @ISA = qw(Exporter);
our @EXPORT_OK = qw(format_thread format_tex_thread thread_messages thread_records);

sub format_thread {
  my @records = thread_records(@_);
  return "" unless @records;
  return join("\n\n", map { format_record($_) } @records) . "\n";
}

sub format_tex_thread {
  my @records = thread_records(@_);
  return tex_document(@records);
}

sub thread_messages {
  return map { $_->{msg} } thread_records(@_);
}

sub thread_records {
  my @records;
  for my $item (@_) {
    push @records, records_from_item($item);
  }

  return sort {
    $a->{epoch} <=> $b->{epoch}
    || $a->{key} cmp $b->{key}
  } @records;
}

sub records_from_item {
  my ($item) = @_;
  return () unless defined $item;

  if (safe_isa($item, 'Msg')) {
    return record_for_msg($item);
  }

  if (safe_isa($item, 'Msg::Dir')) {
    my @records;
    for my $path ($item->message_files) {
      my $msg = eval { $item->msg($path) };
      if (!$msg) {
        warn "skip unreadable message $path: $@\n";
        next;
      }
      push @records, record_for_msg($msg, $path);
    }
    return @records;
  }

  if (ref($item) eq 'ARRAY') {
    return map { records_from_item($_) } @$item;
  }

  if (!ref($item) || safe_isa($item, 'Path::Tiny')) {
    return records_from_item(Msg::Dir->new(maildir => $item));
  }

  die "thread formatter expects Msg, Msg::Dir, path, or arrayref";
}

sub record_for_msg {
  my ($msg, $path) = @_;
  my $key = defined($path) ? "$path" : $msg->filename;
  my $msg = {
    msg   => $msg,
    path  => $path,
    key   => $key,
    epoch => record_epoch($msg, $path),
  };
  return $msg;
}

sub record_epoch {
  my ($msg, $path) = @_;
  my $epoch = $msg->epoch;
  return $epoch if $epoch;

  if (defined $path) {
    my $bn = path($path)->basename;
    if ($bn =~ /^(\d{8})-(\d{6})-/) {
      my ($d, $t) = ($1, $2);
      my $parsed = eval {
        Time::Piece->strptime("$d-$t", "%Y%m%d-%H%M%S")->epoch;
      };
      return $parsed if defined $parsed;
    }
    my @stat = stat($path);
    return $stat[9] if @stat;
  }

  return 0;
}

sub format_record {
  my ($record) = @_;
  my $display = display_record($record);

  my @out = ("----");
  for my $h (@{$display->{headers}}) {
    my ($name, $value) = @$h;
    push @out, "$name: $value" if length $value;
  }
  push @out, "", length($display->{body}) ? $display->{body} : "[no text body]";

  return join("\n", @out);
}

sub format_message {
  my ($msg) = @_;
  return format_record(record_for_msg($msg));
}

sub display_record {
  my ($record) = @_;
  my $msg = $record->{msg};

  my @headers = (
    [ From    => $msg->from ],
    [ To      => $msg->to ],
    [ Date    => display_date($msg) ],
    [ Subject => $msg->subject ],
    [ 'Source-MD5' => $msg->md5 ],
  );

  my @clean_headers;
  for my $h (@headers) {
    my ($name, $value) = @$h;
    $value //= '';
    $value =~ s/\s+/ /g;
    $value =~ s/^\s+|\s+$//g;
    push @clean_headers, [$name, $value] if length $value;
  }

  my $body = trim_quoted_text($msg->body);
  $body =~ s/\A\s+//;
  $body =~ s/\s+\z//;

  return {
    headers => \@clean_headers,
    body    => $body,
    record  => $record,
  };
}

sub tex_document {
  my (@records) = @_;
  my @out = (
    q{\documentclass[11pt]{article}},
    q{\usepackage{iftex}},
    q{\ifPDFTeX},
    q{  \usepackage[T1]{fontenc}},
    q{  \usepackage[utf8]{inputenc}},
    q{\else},
    q{  \usepackage{fontspec}},
    q{\fi},
    q{\usepackage[margin=1in]{geometry}},
    q{\usepackage[hidelinks]{hyperref}},
    q{\usepackage{attachfile2}},
    q{\usepackage{fvextra}},
    q{\usepackage{parskip}},
    q{\DefineVerbatimEnvironment{MsgBody}{Verbatim}{breaklines,breakanywhere,fontsize=\small}},
    q{\newcommand{\MsgHeader}[2]{\noindent\textbf{#1:} #2\par}},
    q{\begin{document}},
    q{\section*{Email Thread}},
    '',
  );

  my $n = 0;
  for my $record (@records) {
    push @out, tex_record(++$n, $record), '';
  }

  push @out, q{\end{document}}, '';
  return join("\n", @out);
}

sub tex_record {
  my ($num, $record) = @_;
  my $display = display_record($record);
  my @out = ("\\subsection*{Message $num}");

  for my $h (@{$display->{headers}}) {
    my ($name, $value) = @$h;
    if ($name eq 'Source-MD5' && defined($record->{path}) && -f $record->{path}) {
      $value = tex_md5_attachment($record, $value);
    } else {
      $value = tex_escape($value);
    }
    push @out, "\\MsgHeader{" . tex_escape($name) . "}{" . $value . "}";
  }

  push @out, q{\begin{MsgBody}};
  push @out, length($display->{body}) ? tex_verbatim_body($display->{body}) : "[no text body]";
  push @out, q{\end{MsgBody}};
  return join("\n", @out);
}

sub tex_md5_attachment {
  my ($record, $md5) = @_;
  my $path = path($record->{path})->absolute;
  my $label = path($record->{path})->basename;
  my $desc = "Original message $label";
  my $md5_tex = tex_escape($md5);
  my $desc_tex = tex_pdf_string($desc);
  my $path_tex = tex_file_arg($path);

  return "\\texttt{$md5_tex} "
    . "\\textattachfile[mimetype=message/rfc822,description={$desc_tex}]"
    . "{$path_tex}{source .eml}";
}

sub tex_escape {
  my ($s) = @_;
  $s //= '';
  $s =~ s/\\/\\textbackslash{}/g;
  $s =~ s/([{}\$&#_%])/\\$1/g;
  $s =~ s/\^/\\textasciicircum{}/g;
  $s =~ s/~/\\textasciitilde{}/g;
  return $s;
}

sub tex_pdf_string {
  my ($s) = @_;
  $s = tex_escape($s);
  $s =~ s/([,\[\]=])/\\$1/g;
  return $s;
}

sub tex_file_arg {
  my ($path) = @_;
  my $s = "$path";
  $s =~ s/([{}])/\\$1/g;
  return $s;
}

sub tex_verbatim_body {
  my ($body) = @_;
  $body =~ s/\A\n+//;
  $body =~ s/\n+\z//;
  $body =~ s/^\\end\{MsgBody\}$/\\ end\{MsgBody\}/mg;
  return $body;
}

sub display_date {
  my ($msg) = @_;
  return $msg->date if defined($msg->date) && length($msg->date);
  return strftime('%Y-%m-%d %H:%M:%S UTC', gmtime($msg->epoch));
}

sub trim_quoted_text {
  die "trim_quoted_text(body)" unless @_ == 1;
  my ($body) = @_;
  $body //= '';
  $body =~ s/\r\n/\n/g;
  $body =~ s/\r/\n/g;

  my @lines = split /\n/, $body, -1;
  my @kept;
  for (my $i = 0; $i < @lines; $i++) {
    my $line = $lines[$i];
    last if starts_quoted_tail(\@lines, $i);
    next if $line =~ /^\s*>/;
    next if $line =~ /^\s*X-Attachment:\s+/i;
    push @kept, $line;
  }

  my $text = join("\n", @kept);
  $text =~ s/[ \t]+\n/\n/g;
  $text =~ s/\n{3,}/\n\n/g;
  return $text;
}

sub starts_quoted_tail {
  my ($lines, $i) = @_;
  my $line = $lines->[$i] // '';

  return 1 if $line =~ /^\s*On .+ wrote:\s*$/i;
  return 1 if $line =~ /^\s*-{2,}\s*Original Message\s*-{2,}\s*$/i;
  return 1 if $line =~ /^\s*_{5,}\s*$/;
  return 1 if $line =~ /^\s*=+\s*$/ && quoted_lines_ahead($lines, $i + 1);

  if ($line =~ /^\s*>/) {
    return 1 if quoted_lines_ahead($lines, $i);
  }

  if ($line =~ /^\s*From:\s+/i) {
    my $headers = 0;
    for my $j ($i + 1 .. min($i + 6, $#$lines)) {
      $headers++ if $lines->[$j] =~ /^\s*(Sent|Date|To|Cc|Subject):\s+/i;
    }
    return 1 if $headers >= 2;
  }

  return 0;
}

sub quoted_lines_ahead {
  my ($lines, $i) = @_;
  my $quoted = 0;
  my $seen = 0;

  for my $j ($i .. min($i + 5, $#$lines)) {
    next if $lines->[$j] =~ /^\s*$/;
    $seen++;
    $quoted++ if $lines->[$j] =~ /^\s*>/;
  }

  return $seen && $quoted >= 2;
}

1;
