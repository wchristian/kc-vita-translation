use strictures 2;
use experimental qw( signatures postderef );
use utf8;
use lib ".";
use Getopt::Long::Descriptive;
use IO::All -binary;
use JSON::MaybeXS;
use dll_us_heap qw( grow_us_heap fill_unused_us_slots );

=head1 NAME

grow_dll_strings.pl - give the C# strings their full translations, for Vita3K

=head1 SYNOPSIS

    perl grow_dll_strings.pl --dll DLL --patch-file FILE

      --dll DLL           the translated Assembly-CSharp.dll to change, in place
      --patch-file FILE   the Vita3K patch file to write, in Vita3K's patch folder, with
                          PCSG00684 in its name

F<translate_utf8_binary.pl> squeezes each translated string of F<Assembly-CSharp.dll> into the
byte length of its Japanese original, with font glyphs that hold two letters each, because the
game's code, compiled ahead of time into F<eboot.bin>, finds the strings by their position. This
writes the full translations elsewhere in the DLL's #US heap instead, and writes a patch file with
which Vita3K points the eboot's entries for those strings at them. That works for the strings that
F<eboot_string_entries.tsv> lists (see F<find_eboot_string_entries.pl>); the others keep their
squeezed versions.

Strings at heap offset 0x4000 or more get their full translations appended to the heap. The
eboot's entries for strings below 0x4000 can only point below 0x4000, so their full translations
go into the room of strings there that no code loads, which F<eboot_unused_strings.tsv> lists, as
far as it holds them.

It reads the full translations from F<dll_strings.cache>, which F<translate_utf8_binary.pl>
writes. A real Vita would need the patch applied to a re-signed eboot, which isn't done yet.

=cut

run();

sub run {
    my ( $opt, $usage ) = describe_options(
        "perl grow_dll_strings.pl %o",
        [ "dll=s",        "the translated DLL to change, in place", { required     => 1 } ],
        [ "patch-file=s", "the Vita3K patch file to write",         { required     => 1 } ],
        [ "help",         "show this",                              { shortcircuit => 1 } ],
    );
    print( $usage->text ), exit if $opt->help;
    my %translations = JSON::MaybeXS->new->decode( io("dll_strings.cache")->utf8->all )->%*;
    my @strings      = grep $translations{ $_->{dll_offset} }, eboot_string_entries();
    my @low          = grep $_->{us_offset} < 0x4000, @strings;
    my @high         = grep $_->{us_offset} >= 0x4000, @strings;
    my ( $dll, @low_offsets ) = fill_unused_us_slots(
        io( $opt->dll )->all,
        [ unused_strings() ],
        map $translations{ $_->{dll_offset} }{en}, @low
    );
    ( $dll, my @high_offsets ) =
      grow_us_heap( $dll, map $translations{ $_->{dll_offset} }{en}, @high );
    io( $opt->dll )->print($dll);
    my @moved = grep $_->[1], map( [ $low[$_], $low_offsets[$_] ], 0 .. $#low ),
      map [ $high[$_], $high_offsets[$_] ], 0 .. $#high;
    my @patches = map patch_line( $_->@*, $translations{ $_->[0]{dll_offset} } ), @moved;
    io( $opt->patch_file )->utf8->print( patch_header(), @patches );
    printf
      "%d of %d translated C# strings now have their full translation, the others stay squeezed\n",
      scalar @moved, scalar keys %translations;
    return;
}

sub eboot_string_entries {
    my @lines = grep !/^#/, io("eboot_string_entries.tsv")->chomp->slurp;
    return map eboot_string_entry( split /\t/ ), @lines;
}

sub eboot_string_entry ( $dll_offset, $us_offset, $segment, $segment_offset ) {
    return {
        dll_offset     => $dll_offset,
        us_offset      => hex $us_offset,
        segment        => $segment,
        segment_offset => hex $segment_offset
    };
}

sub unused_strings    #
{ map hex( ( split /\t/ )[1] ), grep !/^#/, io("eboot_unused_strings.tsv")->chomp->slurp }

sub patch_header {
    return
        "# Written by kc-vita-translation's grow_dll_strings.pl: points the game's C# strings at\n"
      . "# their full translations in Assembly-CSharp.dll. Each line replaces the 2 or 4 bytes of a\n"
      . "# string's heap offset, encoded as Mono does, in the eboot's got_info table.\n";
}

# Mono encodes heap offsets in big-endian bytes: offsets below 0x4000 in 2 bytes with the top bit
# set, and larger ones in 4 bytes with the top 2 bits set. The new offset needs as many bytes as
# the old one.
sub patch_line ( $string, $new_offset, $translation ) {
    my @bytes =
      $string->{us_offset} < 0x4000
      ? unpack( "C2", pack "n", 0x8000 | $new_offset )
      : unpack( "C4", pack "N", 0xC0000000 | $new_offset );
    my $comment = "$translation->{ja} => $translation->{en}" =~ s/\n/\\n/gr =~ s/\r/\\r/gr;
    return sprintf "# %s\n%d:0x%X %s\n", $comment, $string->{segment}, $string->{segment_offset},
      join " ", map sprintf( "0x%02X", $_ ), @bytes;
}
