# Tests whole_word_glyphs.pm, which fits translations into the Vita patch's byte lengths with
# whole-word glyphs and spaces.
use Test2::V0;
use strictures 2;
use experimental qw( signatures postderef );
use utf8;
use lib ".";
use whole_word_glyphs 'whole_word_glyphs';

my %GLYPHS =
  ( Construction => "\x{E000}", Transport => "\x{E001}", Ship => "\x{E002}", Con => "\x{E003}" );

is [ whole_word_glyphs( ["Construction"], "UTF-16LE", 4, \%GLYPHS ) ], [ "\x{E000}", " " ],
  "a word with a glyph gets padded with spaces";
is [ whole_word_glyphs( ["Transport Construction"], "UTF-16LE", 10, \%GLYPHS ) ],
  [ "\x{E001}", " ", "\x{E000}", "  " ],
  "the padding goes to the end, as one part";
is [ whole_word_glyphs( ["Transport Ship Construction"], "UTF-16LE", 10, \%GLYPHS ) ],
  [ "\x{E001}", " ", "\x{E002}", " ", "\x{E000}" ],
  "no padding where the glyphs fill the length exactly";
is [ whole_word_glyphs( ["Transport Construction"], "UTF-16LE", 4, \%GLYPHS ) ], [],
  "nothing where the whole words are too long";
is [ whole_word_glyphs( ["Constructions"], "UTF-16LE", 4, \%GLYPHS ) ], [],
  "only whole words get a glyph";
is [ whole_word_glyphs( [ "{0}", " Ship", "[-]" ], "UTF-16LE", 18, \%GLYPHS ) ],
  [ "{0}", " ", "\x{E002}", "[-]", " " ],
  "color codes and format items stay as they are";
is [ whole_word_glyphs( ["Con Construction"], "UTF-8", 10, \%GLYPHS ) ],
  [ "Con", " ", "\x{E000}", "   " ],
  "in UTF-8, a glyph that isn't shorter than its word stays unused, and spaces are one byte";

done_testing;
