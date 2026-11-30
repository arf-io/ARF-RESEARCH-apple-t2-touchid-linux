# Catalina Recovery has Perl but omits the xattr CLI. Use Darwin's getxattr
# and setxattr ABI for the single fixture attribute. See Apple's xnu-6153.141.1
# bsd/kern/syscalls.master, entries 234 and 236.
use strict;
use warnings;
my ($action, $path, $name, $value) = @ARGV;
die "expected Catalina and the fixture attribute" unless
    $^O eq 'darwin' && $name eq 'org.example.apfs-fixture';
if ($action eq 'get') {
    my $buffer = "\0" x 128;
    my $count = syscall(234, $path, $name, $buffer, length($buffer), 0, 0);
    die "getxattr $path: $!" if $count < 0;
    print substr($buffer, 0, $count);
} elsif ($action eq 'set' && defined $value) {
    syscall(236, $path, $name, $value, length($value), 0, 0) == 0
        or die "setxattr $path: $!";
} else {
    die "expected get or set";
}
