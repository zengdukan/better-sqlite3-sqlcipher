package Time::Piece;

use strict;
use warnings;
use Exporter qw(import);
use POSIX ();

our @EXPORT = qw(gmtime localtime);

my %MONTH = (
    Jan => 0, Feb => 1, Mar => 2, Apr => 3, May => 4, Jun => 5,
    Jul => 6, Aug => 7, Sep => 8, Oct => 9, Nov => 10, Dec => 11,
);

sub localtime {
    my $epoch = @_ ? shift : CORE::time();
    return bless { parts => [CORE::localtime($epoch)] }, __PACKAGE__;
}

sub gmtime {
    my $epoch = @_ ? shift : CORE::time();
    return bless { parts => [CORE::gmtime($epoch)] }, __PACKAGE__;
}

sub strptime {
    my ($class, $value, $format) = @_;
    die "Unsupported Time::Piece format: $format\n" unless $format eq '%d %b %Y';
    my ($day, $month_name, $year) = $value =~ /\A\s*(\d{1,2})\s+([A-Za-z]{3})\s+(\d{4})\s*\z/
        or die "Invalid Time::Piece value: $value\n";
    my $month = $MONTH{ucfirst lc $month_name};
    die "Invalid Time::Piece month: $month_name\n" unless defined $month;
    return bless { parts => [0, 0, 0, $day, $month, $year - 1900, 0, 0, -1] }, $class;
}

sub strftime {
    my ($self, $format) = @_;
    return POSIX::strftime($format, @{$self->{parts}});
}

1;
