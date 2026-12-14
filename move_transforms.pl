# Moves UI elements of the built game, by setting the local position in their Transforms as
# transform_mods.cache lists them: per asset file, per path ID of the element's GameObject. UnityEX
# doesn't unpack Transforms, so this patches the asset files after import_files_to_assets.pl.
use strictures 2;
use experimental qw( signatures postderef );
use IO::All -binary;
use JSON::MaybeXS;

my $MEDIA = "../kc_translation_mod_candidate/repatch/PCSG00684/Media";

run();

sub run {
    my %mods = JSON::MaybeXS->new( relaxed => 1 )->decode( io("transform_mods.cache")->utf8->all )->%*;
    for my $file ( sort keys %mods ) {
        my $content = io("$MEDIA/$file")->all;
        move_transform( \$content, $file, $_, $mods{$file}{$_} ) for sort keys $mods{$file}->%*;
        io("$MEDIA/$file")->print($content);
    }
    return;
}

# A Transform's data starts with its GameObject (file ID 0, then the path ID), its rotation and its
# local position. UI elements aren't rotated, and the identity rotation tells the Transform apart
# from the GameObject's other components, such as its UILabel, which start the same way.
sub move_transform ( $content, $file, $game_object, $position ) {
    my $head = pack "V q< f<4", 0, $game_object, 0, 0, 0, 1;
    my @hits;
    my $from = 0;
    while ( ( my $hit = index $$content, $head, $from ) != -1 ) {
        push @hits, $hit;
        $from = $hit + 1;
    }
    die "$file: found the Transform of GameObject $game_object " . @hits . " times instead of once\n"
      if @hits != 1;
    my %offset = ( x => 28, y => 32 );
    for my $axis ( grep defined $position->{$_}, sort keys %offset ) {
        substr( $$content, $hits[0] + $offset{$axis}, 4 ) = pack "f<", $position->{$axis};
    }
    printf "%s: GameObject %d moved to %s\n", $file, $game_object,
      join ", ", map "$_ $position->{$_}", grep defined $position->{$_}, sort keys %offset;
    return;
}
