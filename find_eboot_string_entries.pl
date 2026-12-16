use strictures 2;
use experimental qw( signatures postderef );
use lib ".";
use Getopt::Long::Descriptive;
use IO::All -binary;
use List::Util qw( first sum0 );
use dll_us_heap qw( metadata_layout us_entries );

=head1 NAME

find_eboot_string_entries.pl - list where the game's code looks up each string of Assembly-CSharp.dll

=head1 SYNOPSIS

    perl find_eboot_string_entries.pl --eboot ELF [--dll DLL]

      --eboot ELF   the decrypted eboot, for example as Vita3K's "ELF Dumping" writes it
      --dll DLL     the untouched DLL (default:
                    ../kc_original/repatch/PCSG00684/Media/Managed/Assembly-CSharp.dll)

The game's C# code is compiled ahead of time into F<eboot.bin>, which loads the strings of
F<Assembly-CSharp.dll> by their offset in its #US heap. Mono keeps one entry per string in the
C<got_info> table of the assembly's compiled module: the patch type 0x11 (C<MONO_PATCH_INFO_LDSTR>),
the image index 0, and the heap offset. Pointing such an entry at a longer copy of the string,
appended to the heap, lets a translation be longer than the Japanese text it replaces.

This writes F<eboot_string_entries.tsv>, with a line per string at heap offset 0x80 or more: its
file offset in the DLL (as the contexts in F<kc.po> give it), its heap offset, and the ELF segment
and offset there of the bytes that hold the heap offset: 4 bytes for offsets of 0x4000 or more,
which can be pointed past the end of the heap, and 2 bytes below that, which can only be pointed
at other offsets below 0x4000. Strings below 0x80 take 1 byte and aren't listed.

It also writes F<eboot_unused_strings.tsv>, with the file offset and heap offset of each string
between 0x80 and 0x4000 that no entry anywhere in the eboot loads, so that their room can take
the full texts of strings below 0x4000.

To get the decrypted eboot, tick "ELF Dumping" in Vita3K's settings (Debug tab) before starting
the game from the game list; it writes every loaded module to F<elfdumps/PCSG00684/> in Vita3K's
folder.

=cut

run();

sub run {
    my ( $opt, $usage ) = describe_options(
        "perl find_eboot_string_entries.pl %o",
        [ "eboot=s", "the decrypted eboot", { required => 1 } ],
        [
            "dll=s",
            "the untouched DLL",
            { default => "../kc_original/repatch/PCSG00684/Media/Managed/Assembly-CSharp.dll" }
        ],
        [ "help", "show this", { shortcircuit => 1 } ],
    );
    print( $usage->text ), exit if $opt->help;
    my $dll     = io( $opt->dll )->all;
    my %strings = map +( $_->{offset} => $_ ), grep $_->{offset} >= 0x80,
      us_entries( $dll, metadata_layout($dll) );
    my $eboot       = io( $opt->eboot )->all;
    my @segments    = elf_segments($eboot);
    my @all_entries = ldstr_entries($eboot);
    my @entries     = only_single_entries( assembly_entries( \%strings, @all_entries ) );
    my @lines       = map sprintf(
        "%d\t0x%x\t%d\t0x%x\n",
        $strings{ $_->{value} }{text_offset},
        $_->{value}, segment_position( \@segments, $_->{pos} + 2 )
      ),
      sort { $a->{value} <=> $b->{value} } @entries;
    io("eboot_string_entries.tsv")
      ->print( "# dll offset\tus offset\tsegment\tsegment offset\n", @lines );
    printf "%d of %d strings at 0x80 or more have an entry, written to eboot_string_entries.tsv\n",
      scalar @entries, scalar keys %strings;
    write_unused_strings( \%strings, @all_entries );
    return;
}

# The program headers: e_phoff, then past e_shoff, e_flags and e_ehsize, e_phentsize and e_phnum.
sub elf_segments ($elf) {
    my ( $table, $entry_size, $count ) = unpack "V x10 v v", substr $elf, 0x1C, 18;
    return map segment_header( $_, substr $elf, $table + $_ * $entry_size, 20 ), 0 .. $count - 1;
}

sub segment_header ( $index, $header ) {
    my ( $type, $offset, undef, undef, $size ) = unpack "V5", $header;
    return { index => $index, type => $type, offset => $offset, size => $size };
}

# Every LDSTR entry with image index 0 whose offset takes 2 or 4 bytes, in any assembly's table.
# The lookahead also finds entries that overlap a match before them, and only offsets that Mono
# would encode in that many bytes count.
sub ldstr_entries ($eboot) {
    my @entries;
    while ( $eboot =~ /\x11\x00(?=([\x80-\xBF].|[\xC0-\xDF]...))/gs ) {
        my $value = length $1 == 2 ? unpack( "n", $1 ) & 0x3FFF : unpack( "N", $1 ) & 0x1FFFFFFF;
        push @entries, { pos => $-[0], value => $value }
          if $value >= ( length $1 == 2 ? 0x80 : 0x4000 );
    }
    return @entries;
}

# Other assemblies' tables also have LDSTR entries for image 0, their own, and a few of their
# offsets happen to be those of Assembly-CSharp's strings. So group the entries into runs, and
# keep the runs in which nearly all entries are Assembly-CSharp's. Bytes elsewhere, such as in the
# code, that only look like an entry, form runs of their own, so the runs need some length too.
sub assembly_entries ( $strings, @entries ) {
    my @runs;
    for my $entry (@entries) {
        push @runs,         [] if not @runs or $entry->{pos} - $runs[-1][-1]{pos} > 0x1000;
        push $runs[-1]->@*, $entry;
    }
    return grep $strings->{ $_->{value} }, map $_->@*, grep is_assembly_run( $strings, $_ ), @runs;
}

sub is_assembly_run ( $strings, $run ) {
    $run->@* >= 10 and sum0( map $strings->{ $_->{value} } ? 1 : 0, $run->@* ) > 0.9 * $run->@*;
}

# Each string has one entry, but 2 bytes inside another entry can look like the entry of a string
# below 0x4000, and then neither can be told apart from the real one, so such strings are left out.
sub only_single_entries (@entries) {
    my %count;
    $count{ $_->{value} }++ for @entries;
    my @several = grep $count{$_} > 1, keys %count;
    die "several entries for a string at 0x4000 or more\n" if grep $_ >= 0x4000, @several;
    printf "left out %d strings below 0x4000 with several entries: %s\n", scalar @several,
      join ", ", map sprintf( "0x%x", $_ ), sort { $a <=> $b } @several;
    return grep $count{ $_->{value} } == 1, @entries;
}

sub segment_position ( $segments, $pos ) {
    my $segment =
      first { $_->{type} == 1 and $pos >= $_->{offset} and $pos < $_->{offset} + $_->{size} }
      $segments->@*;
    die sprintf "file offset 0x%x is in no loaded segment\n", $pos if not $segment;
    return ( $segment->{index}, $pos - $segment->{offset} );
}

# Any entry in the eboot counts here, also in other assemblies' tables, so that a string that
# might be loaded is never overwritten.
sub write_unused_strings ( $strings, @entries ) {
    my %loaded = map +( $_->{value} => 1 ), @entries;
    my @unused = sort { $a <=> $b } grep +( $_ < 0x4000 and not $loaded{$_} ), keys $strings->%*;
    io("eboot_unused_strings.tsv")->print( "# dll offset\tus offset\n",
        map sprintf( "%d\t0x%x\n", $strings->{$_}{text_offset}, $_ ), @unused );
    printf "%d strings between 0x80 and 0x4000 are never loaded, written to"
      . " eboot_unused_strings.tsv\n", scalar @unused;
    return;
}
