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
use List::Util qw( first max min pairs );
use Encode qw( decode );
use Imager;
use Imager::Font::Wrap;
use label;

# All 7 fonts of the game are replaced with the same one, made from fonts/ume-pgs4.ttf. Measure in
# that one rather than in fonts/ume-pgs4.ttf, because it also has the icons of font_mod_icons/.
my $FONT = "../kc_original_unpack_modded/repatch/PCSG00684/Media/Unity_Assets_Files/sharedassets3"
  . "/A-OTF-UDShinGoPro-Regular.ttf";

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
      sprintf( "needs %d lines, has room for %d (Japanese %d)", $en_lines, $room, $ja_lines );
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

# NGUI shrinks a label's font size step by step until its text fits the box without breaking a
# word that isn't Japanese, so this returns the size that NGUI ends up with.
sub shrunk_size ( $font, $label, $text ) {
    return ( first { fits( $font, $label, $text, $_ ) } reverse 1 .. $label->font_size ) // 1;
}

sub fits ( $font, $label, $text, $size ) {
    return (  line_count( $font, $label, $text, $size ) <= max_lines( $label, $size )
          and longest_word( $font, $label, $text, $size ) <= $label->width );
}

# NGUI fits as many lines as the box's height holds, and no more than max_line_count, if set.
sub max_lines ( $label, $size ) {
    my $fitting = int( $label->height / ( $size + $label->spacing_y ) + 0.01 );
    return $label->max_line_count ? min( $label->max_line_count, $fitting ) : $fitting;
}

sub line_count ( $font, $label, $text, $size ) {
    my ( $visible, $width ) = ( visible_text( $label, $text ), $label->width );
    return narrow_line_count( $font, $visible, $size, $width ) if 2 * $size >= $width;
    my @box = Imager::Font::Wrap->wrap_text(
        font   => $font,
        size   => $size,
        width  => $width,
        string => $visible,
    );
    die sprintf "can't wrap '%s' at size %d into %d px: %s\n", $text, $size, $width, Imager->errstr
      if not @box;
    my $line_height = $font->bounding_box( string => "M", size => $size )->font_height;
    return sprintf "%.0f", $box[3] / $line_height;
}

# Imager::Font::Wrap refuses boxes narrower than two em, so this counts the lines in those by
# starting a new line at each character that doesn't fit, as there's no room for whole words.
sub narrow_line_count ( $font, $text, $size, $width ) {
    my $lines = 0;
    for my $paragraph ( split /\n/, $text ) {
        my $line = "";
        $lines++;
        for my $char ( split //, $paragraph ) {
            $line .= $char;
            next if length $line == 1 or width_of( $font, $line, $size ) <= $width;
            $lines++;
            $line = $char;
        }
    }
    return $lines;
}

sub width_of ( $font, $text, $size )    #
{ $font->bounding_box( string => $text, size => $size )->advance_width }

sub widest_line ( $font, $label, $text, $size ) {
    return max map width_of( $font, $_, $size ), split /\n/, visible_text( $label, $text );
}

# NGUI breaks lines between any two Japanese characters, but other words only at spaces.
sub longest_word ( $font, $label, $text, $size ) {
    return max 0, map width_of( $font, $_, $size ),
      visible_text( $label, $text ) =~ /[^\s\x{3000}-\x{FFFF}]+/g;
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
game, made from fonts/ume-pgs4.ttf. Spacing between letters is not counted. Icons from
font_mod_icons/ are shown as <U+F380> and the like. Each label is named by its msgctxt in kc.po,
where a translation for only that label can replace the generic one. Labels with the same text
and box in several scenes are listed together.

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
