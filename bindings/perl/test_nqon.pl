use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin";
use NQON;

open my $fh, '<', "$FindBin::Bin/../../examples/project-latest.nqon" or die $!;
local $/;
my $text = <$fh>;
my $doc = NQON::parse($text);
die "mismatch" unless $doc->{name} eq 'demo' && $doc->{version} eq '>' && $doc->{packages}{forge} eq '>';
print "PERL_BINDINGS_OK\n";
