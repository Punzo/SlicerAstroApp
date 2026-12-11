#!/usr/bin/env perl
# The part of GNU timeout used by the CI scripts, for macOS without coreutils
# (perl is part of macOS):
#
#   timeout.pl [--signal=SIGNAL] DURATION COMMAND [ARGUMENTS...]
#
# DURATION in seconds, or with the suffix s, m or h. COMMAND runs in its own
# process group; at the time limit the whole group gets SIGNAL (TERM by
# default), and KILL 10 s later if it is still running. The exit status is the
# one of COMMAND, 124 at the time limit (as GNU timeout).
use strict;
use warnings;
use POSIX ();

my $signal = 'TERM';
if (@ARGV && $ARGV[0] =~ /^--signal=(\w+)$/) {
  $signal = $1;
  $signal =~ s/^SIG//;
  shift @ARGV;
}
my $duration = shift @ARGV;
die "usage: timeout.pl [--signal=SIGNAL] DURATION COMMAND...\n" unless defined $duration && @ARGV;
my %unit = ('' => 1, s => 1, m => 60, h => 3600);
$duration =~ /^(\d+(?:\.\d+)?)([smh]?)$/ or die "timeout.pl: invalid duration $duration\n";
my $seconds = int($1 * $unit{$2} + 0.5);

my $pid = fork();
die "timeout.pl: fork failed: $!\n" unless defined $pid;
if ($pid == 0) {
  setpgrp(0, 0);
  exec { $ARGV[0] } @ARGV or do { print STDERR "timeout.pl: $ARGV[0]: $!\n"; POSIX::_exit(127); };
}

my $timedOut = 0;
local $SIG{ALRM} = sub {
  $timedOut = 1;
  kill $signal, -$pid;
  # the group is killed if it is still running 10 s later
  local $SIG{ALRM} = sub { kill 'KILL', -$pid; };
  alarm 10;
};
alarm $seconds;
my $waited;
do { $waited = waitpid($pid, 0); } while ($waited == -1 && $!{EINTR});
my $status = $?;
alarm 0;

exit 124 if $timedOut;
exit($status & 127 ? 128 + ($status & 127) : $status >> 8);
