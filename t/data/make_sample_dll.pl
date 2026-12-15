use strictures 2;
use experimental qw( signatures postderef );
use File::Temp 'tempdir';
use FindBin '$Bin';
use lib "$Bin/../..";
use Getopt::Long::Descriptive;
use IO::All -binary;
use IPC::Run3 'run3';
use dll_us_heap 'metadata_layout';

=head1 NAME

make_sample_dll.pl - make t/data/sample.dll, the assembly that t/dll_us_heap.t grows

=head1 SYNOPSIS

    perl t/data/make_sample_dll.pl [--mono PATH] [--mcs PATH]

      --mono PATH   run mcs with this mono, as on Windows, where mcs.exe is a .NET program
      --mcs PATH    Mono's C# compiler (default: mcs)

For example, with Mono installed on Windows, from Cygwin:

    perl t/data/make_sample_dll.pl --mono "/cygdrive/c/Program Files (x86)/Mono/bin/mono.exe" \
      --mcs "C:/Program Files (x86)/Mono/lib/mono/4.5/mcs.exe"

It compiles F<t/data/sample.cs> and gives the result the layout of the game's
F<Assembly-CSharp.dll>, which F<dll_us_heap.pm> needs: the metadata ends the first section. The
Mono 2 compiler that built the game's DLL put the import table and the entry point stub before
the metadata, while today's compilers put them after it. So this cuts them off the end of the
first section and clears the data directories and the entry point that point at them. Windows
can't load the result, but it's still a valid .NET assembly to tools that only read it, such
as monodis.

=cut

run();

sub run {
    my ( $opt, $usage ) = describe_options(
        "perl t/data/make_sample_dll.pl %o",
        [ "mono=s", "run mcs with this mono" ],
        [ "mcs=s",  "Mono's C# compiler", { default      => "mcs" } ],
        [ "help",   "show this",          { shortcircuit => 1 } ],
    );
    print( $usage->text ), exit if $opt->help;
    my $compiled = tempdir( CLEANUP => 1 ) . "/sample.dll";
    my @mcs = ( $opt->mono || (), $opt->mcs, qw( -nologo -target:library -optimize+ -debug- ) );
    run3 [ @mcs, "-out:" . win_path($compiled), win_path("$Bin/sample.cs") ];
    die "mcs failed with exit code " . ( $? >> 8 ) . "\n" if $?;
    io("$Bin/sample.dll")->print( end_text_with_metadata( io($compiled)->all ) );
    return;
}

sub win_path ($path) { $^O eq "cygwin" ? Cygwin::posix_to_win_path($path) : $path }

sub end_text_with_metadata ($bytes) {
    my $layout       = metadata_layout($bytes);
    my $optional     = $layout->{pe_optional};
    my $text         = $layout->{sections}[0];
    my $metadata_end = $layout->{metadata_rva} + $layout->{metadata_size};
    my $text_end     = $text->{rva} + $text->{vsize};
    my $cut          = $text_end - $metadata_end;
    substr( $bytes, $text->{raw_pos} + $metadata_end - $text->{rva}, $cut ) = "\0" x $cut;
    substr( $bytes, $text->{header} + 8, 4 ) = pack "V", $metadata_end - $text->{rva};
    substr( $bytes, $optional + 16,      4 ) = pack "V", 0;    # AddressOfEntryPoint
    my $directory_count = unpack "V", substr $bytes, $optional + 92, 4;

    for my $directory ( 0 .. $directory_count - 1 ) {
        my $pos = $optional + 96 + 8 * $directory;
        my ( $rva, $size ) = unpack "V V", substr $bytes, $pos, 8;
        # The import address table lies before the metadata, but holds RVAs into the cut part.
        my $is_iat = $directory == 12;
        next if not( $is_iat or $rva >= $metadata_end and $rva < $text_end );
        substr( $bytes, $text->{raw_pos} + $rva - $text->{rva}, $size ) = "\0" x $size if $is_iat;
        substr( $bytes, $pos, 8 ) = pack "V V", 0, 0;
    }
    return $bytes;
}
