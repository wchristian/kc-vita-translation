# Reports the translated UI labels whose text doesn't fit them in the game, into
# report_label_overflow. Run it after translate_utf8_binary.pl, which writes the translated labels
# into ../kc_original_unpack_modded and lists all labels in labelprops.cache, and after
# modify_fonts_and_inject.pl, which puts the font that the patch gives the game there.
use strictures 2;
use experimental qw( signatures postderef );
use utf8;
use lib ".";
use IO::All;
use JSON::MaybeXS;
use List::Util qw( first max min pairs sum0 );
use Encode qw( decode );
use Imager;
use label;

# All 7 fonts of the game are replaced with the same one, made from fonts/ume-pgs4.ttf. Measure in
# that one rather than in fonts/ume-pgs4.ttf, because it also has the icons of font_mod_icons/.
my $FONT = "../kc_original_unpack_modded/repatch/PCSG00684/Media/Unity_Assets_Files/sharedassets3"
  . "/A-OTF-UDShinGoPro-Regular.ttf";
my %ADVANCE;

run();

sub run {
    binmode $_, ":encoding(UTF-8)" for *STDOUT, *STDERR;
    die "$FONT doesn't exist, run modify_fonts_and_inject.pl first\n" if not -e $FONT;
    die Imager->errstr unless    #
      my $font = Imager::Font->new( file => $FONT, type => "ft2" );
    # Measure without hinting, because FreeType rejects the hinting bytecode of the Ume fonts.
    $font->hinting( hints => 0 );
    my @translated   = translated_labels();
    my @placeholders = grep is_placeholder( $_->{ja} ), @translated;
    my @findings     = map judge_label( $font, $_ ), grep !is_placeholder( $_->{ja} ), @translated;
    io("report_label_overflow")->utf8->print( report( scalar @placeholders, @findings ) );
    printf "%d of %d translated labels don't fit, see report_label_overflow\n",
      scalar @findings, scalar @translated;
    return;
}

sub translated_labels {
    my %labels = JSON::MaybeXS->new->decode( io("labelprops.cache")->utf8->all )->%*;
    my @translated;
    for my $file ( sort keys %labels ) {
        ( my $modded = $file ) =~ s@^\.\./kc_original_unpack/@../kc_original_unpack_modded/@;
        next if not -e $modded;
        my ( $original, $translation ) = map label->new($_), $file, $modded;
        my ( $ja, $en ) = map decode( "UTF-8", $_->text ), $original, $translation;
        next if $ja eq $en;
        push @translated, { file => $file, label => $translation, ja => $ja, en => $en };
    }
    return @translated;
}

# The game replaces some label texts while it runs, and many of their placeholders are a word
# repeated to fill the box, such as 装備名装備名装備名.
sub is_placeholder ($text) { $text =~ /^(.+)\1+$/s }

# Returns nothing for a label whose translation fits, and otherwise the label with what is wrong
# and a score of how bad it is, higher being worse.
sub judge_label ( $font, $translated ) {
    # NGUI 3's UILabel overflow modes, in the order of their numbers: what a label does with text
    # that doesn't fit its box.
    my @judges = ( \&judge_shrink, \&judge_clamp, \&judge_resize_freely, \&judge_resize_height );
    return unless    #
      my ( $kind, $score, $what ) =
      $judges[ $translated->{label}->overflow ]->( $font, $translated->@{qw( label ja en )} );
    return { %$translated, kind => $kind, score => $score, what => $what };
}

sub judge_shrink ( $font, $label, $ja, $en ) {
    my ( $ja_size, $en_size ) = map shrunk_size( $font, $label, $_ ), $ja, $en;
    return if $en_size >= $ja_size;
    my $full = $label->font_size;
    return shrunk => 1 - $en_size / $full,
      sprintf( "shrinks to %d%% (Japanese %d%%)", map 100 * $_ / $full, $en_size, $ja_size );
}

sub judge_clamp ( $font, $label, $ja, $en ) {
    my ( $ja_lines, $en_lines ) = map line_count( $font, $label, $_, $label->font_size ), $ja, $en;
    my $room = max_lines( $label, $label->font_size );
    # A label whose Japanese text doesn't fit either probably gets its text while the game runs.
    return if $en_lines <= $room or $ja_lines > $room;
    return "cut off" => $en_lines - $room,
      sprintf( qq{needs %d lines, has room for %d (Japanese %d), shows "%s"},
        $en_lines, $room, $ja_lines, shown_text( clamped_text( $font, $label, $en ) ) );
}

sub judge_resize_freely ( $font, $label, $ja, $en ) {
    my ( $ja_width, $en_width ) = map widest_line( $font, $label, $_, $label->font_size ), $ja, $en;
    return if $en_width <= $ja_width;
    return wider => $en_width - $ja_width,
      sprintf( "grows %d px wider, %d instead of %d", $en_width - $ja_width, $en_width, $ja_width );
}

sub judge_resize_height ( $font, $label, $ja, $en ) {
    my ( $ja_lines, $en_lines ) = map line_count( $font, $label, $_, $label->font_size ), $ja, $en;
    return if $en_lines <= $ja_lines;
    return taller => $en_lines - $ja_lines,
      sprintf( "grows to %d lines instead of %d", $en_lines, $ja_lines );
}

# The rules below follow UILabel.ProcessText and NGUIText in the game's Assembly-CSharp.dll.

# NGUI shrinks a label's font size two steps at a time until its text fits the box without breaking
# a word, and keeps the smallest size it tried if nothing fits.
sub shrunk_size ( $font, $label, $text ) {
    my @sizes = grep +( ( $label->font_size - $_ ) % 2 == 0 ), reverse 1 .. $label->font_size;
    return ( first { fits( $font, $label, $text, $_ ) } @sizes ) // $sizes[-1];
}

sub fits ( $font, $label, $text, $size ) {
    my ( $lines, $unbroken ) = wrap( $font, $label, $text, $size );
    return ( $unbroken and $lines <= max_lines( $label, $size ) );
}

# NGUI fits as many lines as the box's height holds, and no more than max_line_count, if set.
sub max_lines ( $label, $size ) {
    my $fitting = int( $label->height / drawn( $label, $size )->{line_height} + 0.01 );
    return $label->max_line_count ? min( $label->max_line_count, $fitting ) : $fitting;
}

# Labels that keep crisp when shrunk render the font at the size they shrink to. The others render
# it at their full size and scale the letters and the spacing down.
sub drawn ( $label, $size ) {
    my $render_size = $label->keep_crisp_when_shrunk ? $size : $label->font_size;
    my $scale       = $size / $render_size;
    return {
        render_size => $render_size,
        scale       => $scale,
        spacing_x   => $label->spacing_x * $scale,
        line_height => ( $render_size + $label->spacing_y ) * $scale,
    };
}

sub line_count ( $font, $label, $text, $size ) { ( wrap( $font, $label, $text, $size ) )[0] }

# NGUIText.WrapText without a line limit: returns how many lines the text takes in the label's
# width, and whether it got there without breaking a word. NGUI starts a new line at the last
# space that fits, but from the first character above U+2FFF on, such as Japanese or an icon, at
# any character, and it breaks a word that is too long for a line where the line ends.
sub wrap ( $font, $label, $text, $size ) {
    my $drawn = drawn( $label, $size );
    my @chars = split //, visible_text( $label, $text );
    my ( $width, $lines, $unbroken, $breaks_anywhere ) = ( $label->width, 1, 1, 0 );
    my ( $room, $word_start, $can_wrap ) = ( $width, 0, 0 );
    for ( my $i = 0 ; $i < @chars ; $i++ ) {
        my $char = $chars[$i];
        $breaks_anywhere = 1 if ord $char > 0x2FFF;
        if ( $char eq "\n" ) {
            ( $room, $word_start, $can_wrap ) = ( $width, $i + 1, 0 );
            $lines++;
            next;
        }
        next unless    #
          my $glyph = glyph_width( $font, $drawn, $char );
        my $advance = $drawn->{spacing_x} + $glyph;
        $room -= $advance;
        if ( is_space($char) and not $breaks_anywhere and $word_start < $i ) {
            ( $word_start, $can_wrap ) = ( $i + 1, 1 );
        }
        next if sprintf( "%.0f", $room ) >= 0;
        $lines++;
        if ($can_wrap) {
            # Go back to the start of the word that didn't fit, to lay it out on the new line.
            ( $room, $can_wrap, $i ) = ( $width, 0, $word_start - 1 );
            next;
        }
        $unbroken = 0 if not is_space($char) and not $breaks_anywhere;
        ( $word_start, $room ) = is_space($char) ? ( $i + 1, $width ) : ( $i, $width - $advance );
    }
    return $lines, $unbroken;
}

# NGUIText.WrapText with the label's line limit, at its full size: returns the text that a label
# which cuts off its text shows. Lines break as in wrap, except the last one that fits the box,
# which keeps every character that fits and cuts the word that doesn't, so that "Entering Dock" in
# a box 51 px wide shows as "Enteri" rather than "Entering".
sub clamped_text ( $font, $label, $text ) {
    my $drawn = drawn( $label, $label->font_size );
    my @chars = split //, visible_text( $label, $text );
    my ( $width, $max_lines ) = ( $label->width, max_lines( $label, $label->font_size ) );
    my ( $shown, $room, $start, $lines, $line_is_empty, $breaks_anywhere ) =
      ( "", $width, 0, 1, 1, 0 );
    my $i = 0;
    for ( ; $i < @chars ; $i++ ) {
        my $char = $chars[$i];
        $breaks_anywhere = 1 if ord $char > 0x2FFF;
        if ( $char eq "\n" ) {
            last if $lines == $max_lines;
            $shown .= join "", @chars[ $start .. $i ];
            ( $room, $start, $line_is_empty ) = ( $width, $i + 1, 1 );
            $lines++;
            next;
        }
        next unless    #
          my $glyph = glyph_width( $font, $drawn, $char );
        my $advance = $drawn->{spacing_x} + $glyph;
        $room -= $advance;
        if ( is_space($char) and not $breaks_anywhere and $start < $i ) {
            $shown .= join "", @chars[ $start .. $i ];
            ( $start, $line_is_empty ) = ( $i + 1, 0 );
        }
        next if sprintf( "%.0f", $room ) >= 0;
        if ( $line_is_empty or $lines == $max_lines ) {
            $shown .= join "", @chars[ $start .. $i - 1 ];
            if ( $lines == $max_lines ) {
                $start = $i;
                last;
            }
            ( $start, $room ) = is_space($char) ? ( $i + 1, $width ) : ( $i, $width - $advance );
        }
        else {
            # Go back to the start of the word that didn't fit, to lay it out on the new line.
            ( $room, $i ) = ( $width, $start - 1 );
        }
        ( $line_is_empty, $shown ) = ( 1, "$shown\n" );
        $lines++;
    }
    $shown .= join "", @chars[ $start .. $i - 1 ];
    # NGUI ends a line by turning the space at its end into the line break.
    return $shown =~ s/ \n/\n/gr =~ s/\s+\z//r;
}

# Unity gives a glyph's advance in whole pixels at the size it renders the font, and NGUI skips
# characters that the font doesn't have.
sub glyph_width ( $font, $drawn, $char ) {
    my $size = $drawn->{render_size};
    $ADVANCE{"$size $char"} //= advance( $font, $size, $char );
    return $ADVANCE{"$size $char"} * $drawn->{scale};
}

sub advance ( $font, $size, $char ) {
    my ($exists) = $font->has_chars( string => $char );
    return 0 if not $exists;
    return sprintf "%.0f", $font->bounding_box( string => $char, size => $size )->advance_width;
}

sub is_space ($char) { $char =~ /[\x{20}\x{2009}\x{200A}\x{200B}]/ }

# NGUIText.CalculatePrintedSize, for a label that grows freely: the widest line, with the spacing
# after each letter.
sub widest_line ( $font, $label, $text, $size ) {
    my $drawn = drawn( $label, $size );
    return max 0, map line_width( $font, $drawn, $_ ), split /\n/, visible_text( $label, $text );
}

sub line_width ( $font, $drawn, $line ) {
    return sum0 map $_ + $drawn->{spacing_x}, grep $_, map glyph_width( $font, $drawn, $_ ),
      split //, $line;
}

# Labels with encoding on hide NGUI's markup, such as colors ([ff0000] ... [-]) and bold ([b]).
sub visible_text ( $label, $text ) {
    return $text if not $label->encoding;
    $text =~ s@\[(?:[0-9a-fA-F]{6}(?:[0-9a-fA-F]{2})?|-|/?(?:[bisuc]|sub|sup)|url=[^\]]*|/url)\]@@g;
    return $text;
}

sub report ( $placeholders, @findings ) {
    my %by_kind;
    push $by_kind{ $_->{kind} }->@*, $_ for @findings;
    my @headings = (
        "cut off" => "Cut off: text that doesn't fit the box is not shown (ClampContent)",
        shrunk    => "Shrunk: the font gets smaller than for the Japanese text (ShrinkContent)",
        wider     => "Wider: the label grows past the Japanese text's width (ResizeFreely)",
        taller    => "Taller: the label grows by more lines than the Japanese text (ResizeHeight)",
    );
    return join "\n", report_header($placeholders),
      map report_kind( $_->[1], $by_kind{ $_->[0] }->@* ),
      grep $by_kind{ $_->[0] }, pairs @headings;
}

sub report_header ($placeholders) {
    return <<"END";
Translated UI labels whose text doesn't fit them, written by report_label_overflow.pl.

Widths are in pixels at the label's font size, measured in the font that the patch gives the
game, made from fonts/ume-pgs4.ttf, and lines are broken and fonts shrunk by the rules of the
game's own NGUI code. Icons from font_mod_icons/ are shown as <U+F380> and the like. Each label is
named by its msgctxt in kc.po, where a translation for only that label can replace the generic
one. Labels with the same text and box in several scenes are listed together.

In Vita3K some texts came out a few pixels wider than measured here, so a label that is cut off
may show a character less than its "shows" says: "Forma" showed as "Form", and "Ship Select" as
"Ship Selec".

$placeholders labels are left out, because their Japanese text is a placeholder that repeats a word,
such as 装備名装備名装備名. The game replaces their text while it runs, and so it probably does
for some of the labels below, such as ship and equipment names.
END
}

sub report_kind ( $heading, @findings ) {
    my %same;
    push $same{ finding_key($_) }->@*, $_ for @findings;
    # Sort groups with equal scores by name, because they come from a hash, so that the report only
    # changes where the findings do.
    my @worst_first =
      sort { $b->[0]{score} <=> $a->[0]{score} or label_ctxt( $a->[0] ) cmp label_ctxt( $b->[0] ) }
      map [ sort { label_ctxt($a) cmp label_ctxt($b) } $_->@* ], values %same;
    return join "\n", sprintf( "== %s: %d ==\n", $heading, scalar @findings ),
      map report_group( $_->@* ), @worst_first;
}

sub finding_key ($finding) {
    my $label = $finding->{label};
    return join "\0", $finding->@{qw( what ja en )}, map $label->$_, qw( width height font_size );
}

sub report_group (@same) {
    my ( $finding, $label ) = ( $same[0], $same[0]{label} );
    my %shown = map +( $_ => shown_text( $finding->{$_} ) ), qw( ja en );
    return sprintf "%s: %s, box %d x %d, font %d\n  ja: %s\n  en: %s\n",
      join( ", ", map label_ctxt($_), @same ), $finding->{what},
      ( map $label->$_, qw( width height font_size ) ), @shown{qw( ja en )};
}

# Icons sit in the Private Use Area, whose characters show as nothing or a box in an editor.
sub shown_text ($text) { $text =~ s/\n/\\n/gr =~ s/(\p{Co})/sprintf "<U+%04X>", ord $1/ger }

# The msgctxt that translate_utf8_binary.pl gives a label in kc.po.
sub label_ctxt ($finding) { ( $finding->{file} =~ m@([^/]+)$@ )[0] . "|-1" }
