# Tests dll_us_heap.pm on t/data/sample.dll, a small assembly with the layout of the game's
# Assembly-CSharp.dll, made by t/data/make_sample_dll.pl.
use Test2::V0;
use strictures 2;
use experimental qw( signatures postderef );
use utf8;
use lib ".";
use Encode 'encode';
use IO::All -binary;
use dll_us_heap qw( metadata_layout us_entries grow_us_heap fill_unused_us_slots );

run();
done_testing;

sub run {
    my $dll    = io("t/data/sample.dll")->all;
    my $layout = metadata_layout($dll);
    test_reading( $dll, $layout );
    test_small_growth( $dll, $layout );
    test_growth_that_moves_sections( $dll, $layout );
    test_refusing_other_layouts( $dll, $layout );
    test_filling_unused_slots( $dll, $layout );
    test_filling_one_slot( $dll, $layout );
    return;
}

sub test_reading ( $dll, $layout ) {
    my @entries = us_entries( $dll, $layout );
    is [ map $_->{text}, @entries ], [ "こんにちは", "Goodbye" ], "us_entries reads the strings";
    is substr( $dll, $entries[0]{text_offset}, 10 ), encode( "UTF-16LE", "こんにちは" ),
      "text_offset is the file offset of the UTF-16 text";
    return;
}

sub test_small_growth ( $dll, $layout ) {
    my ( $grown, @offsets ) = grow_us_heap( $dll, "Hello", "提督" );
    my $grown_layout = metadata_layout($grown);
    my %texts        = map +( $_->{offset} => $_->{text} ), us_entries( $grown, $grown_layout );
    is $texts{ $offsets[0] }, "Hello", "the first added string reads back at its offset";
    is $texts{ $offsets[1] }, "提督",    "the second added string reads back at its offset";
    is $texts{1},             "こんにちは", "an old string keeps its offset";
    is stream( $grown, $grown_layout, "#~" ), stream( $dll, $layout, "#~" ), "#~ stays the same";
    is stream( $grown, $grown_layout, "#Strings" ), stream( $dll, $layout, "#Strings" ),
      "#Strings stays the same";
    is stream( $grown, $grown_layout, "#Blob" ), stream( $dll, $layout, "#Blob" ),
      "#Blob stays the same";
    is stream( $grown, $grown_layout, "#GUID" ), stream( $dll, $layout, "#GUID" ),
      "#GUID stays the same";
    is substr( stream( $grown, $grown_layout, "#US" ), 0, $layout->{streams}{"#US"}{size} ),
      stream( $dll, $layout, "#US" ), "the old strings stay the same at the start of #US";
    is [ map $_->{rva}, $grown_layout->{sections}->@* ], [ map $_->{rva}, $layout->{sections}->@* ],
      "a small growth moves no section in memory";
    is resource_data( $grown, $grown_layout ), resource_data( $dll, $layout ),
      "the version resource reads the same";
    return;
}

# The sample's first section ends a few hundred bytes after its start, and the next one starts
# 0x2000 bytes after it, so 10 KB of new strings move the later sections up by 0x2000.
sub test_growth_that_moves_sections ( $dll, $layout ) {
    my $long = "長" x 5000;
    my ( $grown, $offset ) = grow_us_heap( $dll, $long );
    my $grown_layout = metadata_layout($grown);
    my %texts        = map +( $_->{offset} => $_->{text} ), us_entries( $grown, $grown_layout );
    is $texts{$offset}, $long, "a string longer than a section reads back at its offset";
    is [ map $grown_layout->{sections}[$_]{rva} - $layout->{sections}[$_]{rva}, 1, 2 ],
      [ 0x2000, 0x2000 ], "the later sections move up in memory by 0x2000";
    is [ map directory( $grown, $grown_layout, $_ ) - directory( $dll, $layout, $_ ), 2, 5 ],
      [ 0x2000, 0x2000 ], "the resource and relocation directories move with them";
    is resource_data( $grown, $grown_layout ), resource_data( $dll, $layout ),
      "the version resource reads the same through the moved RVAs of its entries";
    is size_of_image( $grown, $grown_layout ) - size_of_image( $dll, $layout ), 0x2000,
      "SizeOfImage grows by as much as the sections move";
    return;
}

sub test_refusing_other_layouts ( $dll, $layout ) {
    my $text = $layout->{sections}[0];
    substr( $dll, $text->{header} + 8, 4 ) = pack "V", $text->{vsize} + 4;
    like dies { grow_us_heap( $dll, "Hello" ) }, qr/the metadata doesn't end the first section/,
      "a DLL with more after the metadata in its first section is refused";
    return;
}

# The sample's two strings sit next to each other, at offsets 1 and 13, and take 28 bytes together.
sub test_filling_unused_slots ( $dll, $layout ) {
    my ( $filled, @offsets ) = fill_unused_us_slots( $dll, [ 13, 1 ], "Hi", "x" x 20, "Hello" );
    is \@offsets, [ 1, undef, 7 ], "the texts that fit go into the joined room, one after another";
    is [ map [ $_->{offset}, $_->{text} ], us_entries( $filled, metadata_layout($filled) ) ],
      [ [ 1, "Hi" ], [ 7, "Hello" ] ], "the texts read back at their offsets, and nothing else";
    is substr( stream( $filled, $layout, "#US" ), 19, 10 ), "\0" x 10,
      "the rest of the room becomes empty strings";
    is length $filled, length $dll, "the assembly keeps its size";
    is stream( $filled, $layout, $_ ), stream( $dll, $layout, $_ ), "$_ stays the same"
      for "#~", "#Strings", "#Blob", "#GUID";
    return;
}

sub test_filling_one_slot ( $dll, $layout ) {
    my ( $filled, $offset ) = fill_unused_us_slots( $dll, [13], "Bye" );
    is [ map [ $_->{offset}, $_->{text} ], us_entries( $filled, metadata_layout($filled) ) ],
      [ [ 1, "こんにちは" ], [ 13, "Bye" ] ], "a string that isn't given as unused stays";
    return;
}

sub stream ( $bytes, $layout, $name ) {
    my $stream = $layout->{streams}{$name};
    return substr $bytes, $layout->{metadata} + $stream->{offset}, $stream->{size};
}

# The data of the first resource, found by following the first entry of each resource directory
# down to a data entry, which holds an RVA.
sub resource_data ( $bytes, $layout ) {
    my $root   = file_offset( $layout, directory( $bytes, $layout, 2 ) );
    my $target = 0x80000000;
    $target = unpack "V", substr $bytes, $root + ( $target & 0x7FFFFFFF ) + 20, 4
      while $target & 0x80000000;
    my ( $rva, $size ) = unpack "V V", substr $bytes, $root + $target, 8;
    return substr $bytes, file_offset( $layout, $rva ), $size;
}

sub directory ( $bytes, $layout, $index )    #
{ unpack "V", substr $bytes, $layout->{pe_optional} + 96 + 8 * $index, 4 }

sub file_offset ( $layout, $rva ) {
    my ($section) = grep +( $rva >= $_->{rva} and $rva < $_->{rva} + $_->{vsize} ),
      $layout->{sections}->@*;
    return $rva - $section->{rva} + $section->{raw_pos};
}

sub size_of_image ( $bytes, $layout ) { unpack "V", substr $bytes, $layout->{pe_optional} + 56, 4 }
