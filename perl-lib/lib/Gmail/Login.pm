package Gmail::Login;

use Nobody::JSON qw(json);

require Exporter;
BEGIN {
  our(@ISA)=qw(Exporter);
};
sub load($) {
  my($data)=json->decode(qx(pass gmail | jq));
  my($user)=shift;
  warn "user=$user\n";
  my($pass)=$data->{$user};
  warn "pass=$pass\n";
  die "no pass" unless defined $pass;
  { user=>$user, pass=>$pass };
}
