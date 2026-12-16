# Reads the user string heap (#US) of a .NET assembly such as Assembly-CSharp.dll, the heap that
# holds the strings the game's C# code uses, and adds strings to it.
package dll_us_heap;
use strictures 2;
use experimental qw( signatures postderef );
use Exporter 'import';
use Encode qw( decode encode );
use List::Util 'first';

our @EXPORT_OK = qw( metadata_layout us_entries grow_us_heap fill_unused_us_slots );

=head1 FUNCTIONS

=head2 metadata_layout

    my $layout = metadata_layout($dll_bytes);

Returns where things are in the assembly: C<sections> (each with C<header>, C<rva>, C<vsize>,
C<raw_pos>, C<raw_size>), C<cli> (the file offset of the CLI header), C<metadata> (the file offset
of the metadata root), C<metadata_rva>, C<metadata_size> and C<streams>, by name, each with
C<header> (the file offset of its stream header), C<offset> and C<size>.

=cut

sub metadata_layout ($bytes) {
    my $pe = unpack "V", substr $bytes, 0x3C, 4;
    die "not a PE file\n" if substr( $bytes, $pe, 4 ) ne "PE\0\0";
    my ( $section_count, $optional_size ) = unpack "v x12 v", substr $bytes, $pe + 6, 16;
    my $optional = $pe + 24;
    die "not a PE32 file\n" if unpack( "v", substr $bytes, $optional, 2 ) != 0x10B;
    my @sections = map section_header( $bytes, $optional + $optional_size + 40 * $_ ),
      0 .. $section_count - 1;
    my %layout  = ( pe_optional => $optional, sections => \@sections );
    my $cli_rva = unpack "V", substr $bytes, $optional + 96 + 8 * 14, 4;
    $layout{cli}                              = file_offset( \@sections, $cli_rva );
    @layout{qw( metadata_rva metadata_size )} = unpack "V V", substr $bytes, $layout{cli} + 8, 8;
    $layout{metadata}                         = file_offset( \@sections, $layout{metadata_rva} );
    $layout{streams}                          = stream_headers( $bytes, $layout{metadata} );
    return \%layout;
}

sub section_header ( $bytes, $header ) {
    my %section = ( header => $header, name => unpack "Z8", substr $bytes, $header, 8 );
    @section{qw( vsize rva raw_size raw_pos )} = unpack "V4", substr $bytes, $header + 8, 16;
    return \%section;
}

sub file_offset ( $sections, $rva ) {
    my $section = first { $rva >= $_->{rva} and $rva < $_->{rva} + $_->{vsize} } $sections->@*;
    die sprintf "RVA 0x%x is in no section\n", $rva if not $section;
    return $rva - $section->{rva} + $section->{raw_pos};
}

# The metadata root: signature, versions, reserved, version string, flags, stream count, and then
# the stream headers, each an offset, a size and a name padded to 4 bytes.
sub stream_headers ( $bytes, $metadata ) {
    die "no metadata signature\n" if substr( $bytes, $metadata, 4 ) ne "BSJB";
    my $version_length = unpack "V", substr $bytes, $metadata + 12, 4;
    my $pos            = $metadata + 16 + $version_length + 2;
    my $stream_count   = unpack "v", substr $bytes, $pos, 2;
    $pos += 2;
    my %streams;
    for ( 1 .. $stream_count ) {
        my ( $offset, $size, $name ) = unpack "V V Z*", substr $bytes, $pos, 40;
        $streams{$name} = { header => $pos, offset => $offset, size => $size };
        $pos += 8 + align( length($name) + 1, 4 );
    }
    return \%streams;
}

sub align ( $value, $to ) { int( ( $value + $to - 1 ) / $to ) * $to }

=head2 us_entries

    my @entries = us_entries( $dll_bytes, $layout );

Returns the strings of the #US heap, each with C<offset> (in the heap, as the code's string tokens
give it), C<text_offset> (the file offset of the string's UTF-16 bytes, as the contexts in
F<kc.po> give it) and C<text>.

=cut

sub us_entries ( $bytes, $layout ) {
    my $us   = $layout->{streams}{"#US"};
    my $heap = $layout->{metadata} + $us->{offset};
    my ( $pos, @entries ) = (1);
    while ( $pos < $us->{size} ) {
        my ( $length, $prefix ) = blob_length( $bytes, $heap + $pos );
        push @entries,
          {
            offset      => $pos,
            text_offset => $heap + $pos + $prefix,
            text        => decode( "UTF-16LE", substr $bytes, $heap + $pos + $prefix, $length - 1 )
          }
          if $length;
        $pos += $prefix + $length;
    }
    return @entries;
}

# The length of a blob or user string, compressed into 1, 2 or 4 big-endian bytes.
sub blob_length ( $bytes, $pos ) {
    my $first = ord substr $bytes, $pos, 1;
    return ( $first, 1 ) if $first < 0x80;
    return ( unpack( "n", substr $bytes, $pos, 2 ) & 0x3FFF, 2 ) if $first < 0xC0;
    return ( unpack( "N", substr $bytes, $pos, 4 ) & 0x1FFFFFFF, 4 );
}

=head2 grow_us_heap

    my ( $new_dll_bytes, @offsets ) = grow_us_heap( $dll_bytes, @texts );

Appends the texts to the #US heap and returns the new assembly and the heap offsets of the texts.
Everything else in the metadata stays byte-identical, because the game's code was compiled ahead
of time against it. It needs the layout of KanColle Kai's Assembly-CSharp.dll: the metadata ends
the first section, and only #Blob and #GUID follow #US. The streams after #US move up, and so do
the sections after the first one, with the data directories and resource entries that point
into them.

=cut

sub grow_us_heap ( $bytes, @texts ) {
    my $layout = metadata_layout($bytes);
    my $text   = $layout->{sections}[0];
    die "the metadata doesn't end the first section\n"
      if $layout->{metadata_rva} + $layout->{metadata_size} != $text->{rva} + $text->{vsize};
    my $us       = $layout->{streams}{"#US"};
    my @after_us = sort grep $layout->{streams}{$_}{offset} > $us->{offset},
      keys $layout->{streams}->%*;
    die "streams other than #Blob and #GUID follow #US: @after_us\n"
      if "@after_us" ne "#Blob #GUID";

    my ( $added, @offsets ) = ("");
    for my $string (@texts) {
        push @offsets, $us->{size} + length $added;
        $added .= us_entry($string);
    }
    $added .= "\0" x ( align( length $added, 4 ) - length $added );
    my $growth = length $added;

    substr $bytes, $layout->{metadata} + $us->{offset} + $us->{size}, 0, $added;
    set_u32( \$bytes, $us->{header} + 4,              $us->{size} + $growth );
    set_u32( \$bytes, $layout->{streams}{$_}{header}, $layout->{streams}{$_}{offset} + $growth )
      for @after_us;
    set_u32( \$bytes, $layout->{cli} + 12, $layout->{metadata_size} + $growth );
    return ( move_later_sections( $bytes, $layout, $growth ), @offsets );
}

=head2 fill_unused_us_slots

    my ( $new_dll_bytes, @offsets ) = fill_unused_us_slots( $dll_bytes, \@unused, @texts );

Writes the texts into the room of #US strings that no code loads, given by their heap offsets in
C<@unused>, and returns the new assembly and the heap offsets of the texts, or undef for each text
that didn't fit. This is for strings whose references in the game's code hold their heap offset in
2 bytes and so can't point at C<grow_us_heap>'s strings, so the texts only go to offsets below
0x4000. Neighbouring unused strings are joined into one room, and its bytes after the last text
become empty strings. Nothing else in the assembly changes.

=cut

sub fill_unused_us_slots ( $bytes, $unused, @texts ) {
    my $layout = metadata_layout($bytes);
    my $heap   = $layout->{metadata} + $layout->{streams}{"#US"}{offset};
    my @rooms  = unused_rooms( $bytes, $heap, $unused );
    my @offsets;
    for my $entry ( map us_entry($_), @texts ) {
        my $room = first { $_->{free} < 0x4000 and $_->{end} - $_->{free} >= length $entry } @rooms;
        push @offsets, $room ? $room->{free} : undef;
        next if not $room;
        substr( $bytes, $heap + $room->{free}, length $entry ) = $entry;
        $room->{free} += length $entry;
    }
    substr( $bytes, $heap + $_->{free}, $_->{end} - $_->{free} ) = "\0" x ( $_->{end} - $_->{free} )
      for grep $_->{free} != $_->{start}, @rooms;
    return ( $bytes, @offsets );
}

sub unused_rooms ( $bytes, $heap, $unused ) {
    my @rooms;
    for my $offset ( sort { $a <=> $b } $unused->@* ) {
        my ( $length, $prefix ) = blob_length( $bytes, $heap + $offset );
        my $end = $offset + $prefix + $length;
        if ( @rooms and $rooms[-1]{end} == $offset ) { $rooms[-1]{end} = $end }
        else { push @rooms, { start => $offset, free => $offset, end => $end } }
    }
    return @rooms;
}

# A user string: its byte length, the UTF-16 text, and a flag byte that says whether the text has
# characters that need special handling (ECMA-335 II.24.2.4).
sub us_entry ($string) {
    my $flag   = $string =~ /[^\x00\x09-\x0D\x20-\x26\x28-\x2C\x2E-\x7E]/ ? "\1" : "\0";
    my $body   = encode( "UTF-16LE", $string ) . $flag;
    my $length = length $body;
    my $prefix =
        $length < 0x80   ? chr $length
      : $length < 0x4000 ? pack( "n", 0x8000 | $length )
      :                    pack( "N", 0xC0000000 | $length );
    return $prefix . $body;
}

sub set_u32 ( $bytes, $pos, $value ) { substr( $$bytes, $pos, 4 ) = pack "V", $value }

# Grows the first section by the bytes inserted into it, pads it to the file alignment, and moves
# the later sections up in the file and, where they would overlap, in memory.
sub move_later_sections ( $bytes, $layout, $growth ) {
    my ( $text, @later ) = $layout->{sections}->@*;
    my $optional = $layout->{pe_optional};
    my ( $section_align, $file_align ) = unpack "V V", substr $bytes, $optional + 32, 8;
    my $new_vsize    = $text->{vsize} + $growth;
    my $new_raw_size = align( $new_vsize, $file_align );
    my $new_text =
      substr( $bytes, $text->{raw_pos}, $new_vsize ) . "\0" x ( $new_raw_size - $new_vsize );
    my $shift = align( $text->{rva} + $new_vsize, $section_align ) - $later[0]{rva};
    $shift = 0 if $shift < 0;

    my $headers      = substr $bytes, 0, $text->{raw_pos};
    my $raw_pos      = $text->{raw_pos} + $new_raw_size;
    my $resource_rva = unpack "V", substr $bytes, $optional + 96 + 8 * 2, 4;
    my $tail         = "";
    for my $section (@later) {
        my $raw = substr $bytes, $section->{raw_pos} + $growth, $section->{raw_size};
        shift_resource_rvas( \$raw, 0, $shift ) if $section->{rva} == $resource_rva;
        set_u32( \$headers, $section->{header} + 12, $section->{rva} + $shift );
        set_u32( \$headers, $section->{header} + 20, $raw_pos );
        $raw_pos += length $raw;
        $tail .= $raw;
    }
    set_u32( \$headers, $text->{header} + 8,  $new_vsize );
    set_u32( \$headers, $text->{header} + 16, $new_raw_size );
    set_u32( \$headers, $optional + 4,        $new_raw_size );    # SizeOfCode
    my $directory_count = unpack "V", substr $headers, $optional + 92, 4;
    for my $directory ( 0 .. $directory_count - 1 ) {
        my $pos = $optional + 96 + 8 * $directory;
        my $rva = unpack "V", substr $headers, $pos, 4;
        set_u32( \$headers, $pos, $rva + $shift ) if $rva and $rva >= $later[0]{rva};
    }
    my $last = $later[-1];
    set_u32(
        \$headers,
        $optional + 56,
        align( $last->{rva} + $shift + $last->{vsize}, $section_align )
    );
    return $headers . $new_text . $tail;
}

# Resource directories hold offsets into their own section, but their data entries hold RVAs.
sub shift_resource_rvas ( $raw, $directory, $shift ) {
    my ( $named, $ids ) = unpack "v v", substr $$raw, $directory + 12, 4;
    for my $entry ( 0 .. $named + $ids - 1 ) {
        my $target = unpack "V", substr $$raw, $directory + 16 + 8 * $entry + 4, 4;
        if ( $target & 0x80000000 ) { shift_resource_rvas( $raw, $target & 0x7FFFFFFF, $shift ) }
        else { set_u32( $raw, $target, unpack( "V", substr $$raw, $target, 4 ) + $shift ) }
    }
    return;
}

1;
