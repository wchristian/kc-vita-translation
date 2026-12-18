use 5.020;
use strictures 2;
use experimental qw( signatures postderef );
use IO::All -binary;
use List::Util qw( max sum0 );

=head1 NAME

font_mod_run.pl - give a font the multi-character glyphs and icons of the patch

=head1 SYNOPSIS

    perl font_mod_run.pl FONT_NAME SOURCE.sfdir TARGET.sfdir

It works on a font that FontForge saved as a folder of SFD files. It replaces TARGET with a copy of
SOURCE and renames the font there to FONT_NAME. Each entry of
F<font_mod_character_pairs> becomes a glyph in the private use area, from U+E000 on, made of
references to the glyphs of its characters, so that the binary-patched strings of
F<Assembly-CSharp.dll> fit more text into their bytes. Each picture in F<font_mod_icons/>
replaces the glyph its file name gives, such as F<F380.txt> for U+F380.
F<modify_fonts_and_inject.pl> runs it.

Adapted from F<font_manipulator.py> of UniFraktur, L<https://svn.code.sf.net/p/unifraktur/code>.

=cut

my %GLYPH_NAMES = (
    " " => "space",
    "-" => "uni2010",
    "'" => "quotesingle",
    "." => "period",
    "(" => "parenleft",
    ")" => "parenright",
    "!" => "exclam",
    '"' => "quotedbl",
    "+" => "plus",
    map +( $_ => (qw( zero one two three four five six seven eight nine ))[$_] ), 0 .. 9,
);

run(@ARGV);

sub run ( $font_name, $source_dir, $target_dir ) {
    copy_font_dir( $source_dir, $target_dir );
    my @props = read_lines("$target_dir/font.props");
    s/\A(FontName:|FullName:|FamilyName:).*/$1 $font_name\n/s for @props;

    my $code_point = 0xE000;
    add_composite_glyph( $target_dir, \@props, sprintf( "uni%X", $code_point++ ), split //, $_ )
      for grep length, map split(/\|/), split /\r?\n/, io("font_mod_character_pairs")->all;

    for my $icon ( sort glob "font_mod_icons/*.txt" ) {
        my ($code) = $icon =~ m{([^/]+)\.txt\z};
        draw_pixel_glyph( $target_dir, \@props, "uni$code", $icon );
    }

    io("$target_dir/font.props")->print(@props);
    return;
}

# Starts from a fresh copy, because the changes below add to what they find: a second run on the
# same folder would add each glyph to the kerning classes again, and keep the glyphs of pairs that
# font_mod_character_pairs no longer has.
sub copy_font_dir ( $source_dir, $target_dir ) {
    io($target_dir)->rmtree if -d $target_dir;
    io($target_dir)->mkdir;
    $_->copy($target_dir) for io($source_dir)->all_files;
    return;
}

# Keeps the line ends, because FontForge writes CRLF on Windows, and the lines this script adds
# end in LF only, as in the Python original whose output the fonts built so far come from.
sub read_lines ($file) { split /(?<=\n)/, io($file)->all }

sub add_composite_glyph ( $dir, $props, $target, @parts ) {
    my $kerning = add_to_kerning_classes( $props, $target, @parts );

    my ( @widths, @encodings, @hstems, @vstems, @dstems );
    for my $part (@parts) {
        for ( read_lines( "$dir/" . glyph_file($part) ) ) {
            if    (/\AWidth:/)    { push @widths, ( split ' ' )[1] }
            elsif (/\AEncoding:/) { push @encodings, [ ( split ' ' )[ 2, 3 ] ] }
            elsif (/\AHStem:/)    { push @hstems,    [ parse_stems( substr $_, 7, -1 ) ] }
            elsif (/\AVStem:/)    { push @vstems,    [ parse_stems( substr $_, 7, -1 ) ] }
            elsif (/\ADStem2:/)   { push @dstems,    [ parse_stems( substr $_, 8, -1 ) ] }
        }
    }

    # Moves each part after the first to the right by the widths of the parts before it. The
    # stems are listed per glyph that has them, so with a part that has none, the index of the
    # stems no longer matches the part's, as in the Python original. A DStem2 hint in a part
    # after the first makes it die, as it did the original, because its pairs have no third
    # number to move.
    my @shifts = (0);
    for my $index ( 1 .. $#parts ) {
        my $shift = $kerning + sum0 @widths[ 0 .. $index - 1 ];
        push @shifts, $shift;
        for my $hstem ( ( $hstems[$index] // [] )->@* ) {
            shift_numbers( $shift, $_->@[ 0, 1 ] ) for ( $hstem->[1] // [] )->@*;
        }
        shift_numbers( $shift, $_->[0][0] )         for ( $vstems[$index] // [] )->@*;
        shift_numbers( $shift, $_->[0]->@[ 0, 2 ] ) for ( $dstems[$index] // [] )->@*;
    }

    my $file = "$dir/" . glyph_file($target);
    my @lines;
    for ( read_lines($file) ) {
        if    (/\A(?:StartChar:|Encoding:|VWidth:|GlyphClass:|Flags:|EndChar)/) { push @lines, $_ }
        elsif (/\AFore/) {
            push @lines, $_;
            push @lines, "Refer: $encodings[$_][1] $encodings[$_][0] N 1 0 0 1 $shifts[$_] 0 2\n"
              for 0 .. $#parts;
        }
        elsif (/\AWidth:/) { push @lines, sprintf "Width: %i\n", $kerning + sum0 @widths }
        elsif (/\ALayerCount:/) {
            push @lines, $_, stem_line( HStem => @hstems ), stem_line( VStem => @vstems ),
              stem_line( DStem2 => @dstems );
        }
    }
    io($file)->print(@lines);
    return;
}

# Adds the new glyph to the kerning classes of its parts and returns the kerning between its
# first two parts, which then moves all parts but the first. A part with only one character
# makes this die once the font has kerning classes, because there is no second part to look up.
sub add_to_kerning_classes ( $props, $target, @parts ) {
    my $kerning = 0;
    my ( $start, $first_count, $second_count, $class, @found );
    for my $index ( 0 .. $#$props ) {
        my $line = $props->[$index];
        if ( $line =~ /\AKernClass2/ ) {
            ( undef, $first_count, $second_count ) = split ' ', $line;
            ( $start, $class ) = ( $index, $first_count - 1 );
            next;
        }
        next if not defined $start;
        if ( $line =~ /\A / and $line !~ /\{\}/ ) {
            my ( undef, @members ) = split ' ', $line;
            my $in_first = $class > 0;
            push @members, $target if grep $_ eq $parts[ $in_first ? 1 : 0 ], @members;
            $found[ $in_first ? 0 : 1 ] = $index
              if grep $_ eq $parts[ $in_first ? 0 : 1 ], @members;
            my $joined = join " ", @members;
            $props->[$index] = " " . length($joined) . " $joined\n";
            $class--;
            next;
        }
        if ( $line =~ /\A / and $found[0] and $found[1] ) {
            my $offset =
              ( $found[0] - $start ) * $second_count + $found[1] - $start - $first_count + 1;
            $kerning = int( ( split /\{\}/, $line )[$offset] =~ s/\A\s+|\s+\z//gr );
        }
        ( $start, @found ) = ();
    }
    return $kerning;
}

sub glyph_file ($glyph) {
    return "$glyph.glyph" if $glyph =~ /\Auni/;
    return ( $GLYPH_NAMES{$glyph} // $glyph =~ s/(\p{Uppercase})/_$1/gr ) . ".glyph";
}

# Splits a stem hint line into stems, each a pair of numbers, the hint's position, followed by
# the positions between < and > that it applies to, if any. Further pairs before a < each become
# a stem of their own.
sub parse_stems ($text) {
    my @stems;
    for my $stem ( grep /\S/, split />/, $text ) {
        my ( $levels, $positions ) = split /</, $stem;
        my @pairs = pairs_of( split ' ', $levels );
        push @stems, map [$_], @pairs[ 0 .. $#pairs - 1 ];
        push @stems, [ $pairs[-1], defined $positions ? [ position_pairs($positions) ] : () ];
    }
    return @stems;
}

# Pairs up the list, with the last element alone in a pair if there is an odd number.
sub pairs_of (@list) { map [ grep defined, @list[ $_, $_ + 1 ] ], grep $_ % 2 == 0, 0 .. $#list }

sub position_pairs ($text) { grep $_->@* == 2, pairs_of( split ' ', $text ) }

# Changes the numbers it gets in place, through @_, which aliases them. Floating point numbers
# stay so, as Python's ast.literal_eval and str kept them in the original.
sub shift_numbers ( $shift, @ ) {
    for ( @_[ 1 .. $#_ ] ) {
        my $result = $_ + $shift;
        $_ = /[.eE]/ && $result !~ /[.eE]/ ? "$result.0" : $result;
    }
    return;
}

# Merges the stems of all parts with the same position into one, with the positions of all of
# them. The Python original merged the stems twice, in place, and so listed the positions of
# every stem after the first twice; the fonts of the patch have no stem hints, so that never
# showed.
sub stem_line ( $name, @stems_per_part ) {
    my ( @merged, %by_levels );
    for my $stem ( map $_->@*, @stems_per_part ) {
        my $key = join " ", $stem->[0]->@*;
        if ( my $existing = $by_levels{$key} ) {
            push $existing->[1]->@*, $stem->[1]->@* if $stem->[1];
            next;
        }
        push @merged, $by_levels{$key} = [ $stem->[0], $stem->[1] ? [ $stem->[1]->@* ] : () ];
    }
    return if not @merged;
    return "$name: " . join( "", map stem_text( $_->@* ) . " ", @merged ) . "\n";
}

sub stem_text ( $levels, $positions = undef )    #
{
    join( " ", $levels->@* )
      . ( $positions ? "<" . join( " ", map $_->@*, $positions->@* ) . ">" : "" );
}

# Draws the glyph from the picture's pixel rows, X filled, one rectangle per run of X in a row,
# leaving out lines that start with #. A pixel is 1/16 of the em, so the picture is sharp at font
# size 16, and the 16 rows span the em from the ascent down to the descent. Each side gets one
# empty pixel.
sub draw_pixel_glyph ( $dir, $props, $target, $picture ) {
    my @rows      = grep !/\A#/, split /\r?\n/, io($picture)->utf8->all;
    my ($ascent)  = map +( split ' ' )[1], grep /\AAscent:/,  @$props;
    my ($descent) = map +( split ' ' )[1], grep /\ADescent:/, @$props;
    my $pixel     = int( ( $ascent + $descent ) / 16 );
    my @outlines;
    for my $row_number ( 0 .. $#rows ) {
        my $top    = $ascent - $row_number * $pixel;
        my $bottom = $top - $pixel;
        while ( $rows[$row_number] =~ /X+/g ) {
            my ( $left, $right ) = map +( $_ + 1 ) * $pixel, $-[0], $+[0];
            push @outlines, "$left $bottom m 1\n", " $left $top l 1\n", " $right $top l 1\n",
              " $right $bottom l 1\n", " $left $bottom l 1\n";
        }
    }
    my $width = ( max( map length, @rows ) + 2 ) * $pixel;

    my $file = "$dir/" . glyph_file($target);
    io($file)->print(
        grep( /\A(?:StartChar:|Encoding:)/, read_lines($file) ),
        "Width: $width\nFlags: W\nLayerCount: 2\nFore\nSplineSet\n",
        @outlines, "EndSplineSet\nEndChar\n"
    );
    return;
}
