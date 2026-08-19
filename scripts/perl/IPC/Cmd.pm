package IPC::Cmd;

use strict;
use warnings;
use Exporter qw(import);
use File::Spec ();

our @EXPORT_OK = qw(can_run);

sub can_run {
    my ($command) = @_;
    return unless defined $command && length $command;

    if (File::Spec->file_name_is_absolute($command) || $command =~ m{[/\\]}) {
        return -f $command && -x _ ? File::Spec->rel2abs($command) : undef;
    }

    for my $directory (File::Spec->path()) {
        next unless defined $directory && length $directory;
        my $candidate = File::Spec->catfile($directory, $command);
        return File::Spec->rel2abs($candidate) if -f $candidate && -x _;
    }

    return;
}

1;
