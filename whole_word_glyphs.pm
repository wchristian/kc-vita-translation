# Fits a translation into the byte length of the Japanese it replaces by writing each word that
# has a paired glyph of its own as that glyph and padding the rest with spaces, so that the Vita
# patch keeps words whole instead of splitting them over several glyphs.
package whole_word_glyphs;
use strictures 2;
use experimental qw( signatures postderef );
use Exporter 'import';
use Encode 'encode';

our @EXPORT_OK = qw( whole_word_glyphs );

=head1 FUNCTIONS

=head2 whole_word_glyphs

    my @parts = whole_word_glyphs( \@parts, "UTF-16LE", $length_target, \%glyphs );

Takes a translation split into parts, where parts that start with C<[> or C<{> (color codes and
format items) stay as they are, the encoding and byte length the result must have, and the glyphs
of F<font_mod_character_pairs> as a hash of text to character. Returns the parts with every word
that has a glyph replaced by it, followed by as many spaces as the byte length needs, as a part
of their own. Returns nothing if the result would be too long.

A word split over several glyphs shows gaps inside it in labels with letter spacing, such as the
arsenal's header, which is why the translators used to pad such translations with spaces by hand.

=cut

sub whole_word_glyphs ( $parts, $enc, $length_target, $glyphs ) {
    my @fitted = map +( /^[\[\{]/ ? $_ : map glyph_if_shorter( $_, $enc, $glyphs ), split /\b/ ),
      $parts->@*;
    my $missing = $length_target - length encode $enc, join "", @fitted;
    my $space   = length encode $enc, " ";
    return if $missing < 0 or $missing % $space;
    return @fitted, ( $missing ? " " x ( $missing / $space ) : () );
}

sub glyph_if_shorter ( $word, $enc, $glyphs ) {
    my $glyph = $glyphs->{$word};
    return $word if not $glyph or length encode( $enc, $glyph ) >= length encode $enc, $word;
    return $glyph;
}

1;
