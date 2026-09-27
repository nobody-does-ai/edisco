package Gmail::Login;

use Nobody::JSON qw(json);

require Exporter;
BEGIN {
  our(@ISA)=qw(Exporter);
};
sub load($) {
  my($data)=json->decode(qx(pass gmail | jq));
  my($user)=shift;
  my($pass)=$data->{$user};
  die "no pass" unless defined $pass;
  { user=>$user, pass=>$pass };
}
