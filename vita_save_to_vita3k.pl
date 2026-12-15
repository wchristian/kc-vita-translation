use strictures 2;
use experimental qw( signatures postderef );
use utf8;
use Getopt::Long::Descriptive;
use IO::All -binary;

=encoding utf8

=head1 NAME

vita_save_to_vita3k.pl - turn the game's save from a Vita into a save folder for Vita3K, so that
saves from other players can be tested in the emulator

=head1 SYNOPSIS

    perl vita_save_to_vita3k.pl [--reopen-last-map] VITA_SAVE VITA3K_SAVE [SLOT ...]

    perl vita_save_to_vita3k.pl --reopen-last-map apollo/PCSG00684_SLOT0 \
      savedata-PCSG00684-apollo-late 2 0 1

VITA_SAVE is the game's save folder copied off a Vita after the system decrypted it, as Apollo
Save Tool exports it (bucanero/apollo-saves has one): F<data0000.bin> to F<data0002.bin>, one per
save slot of the game, and F<sce_sys/sdslot.dat>, which holds the name, subtitle, details and date
that the save dialog shows for each slot.

VITA3K_SAVE is the folder to create, laid out like the one Vita3K keeps in
F<ux0/user/00/savedata/PCSG00684>: the data files, and a F<SlotParam_N.bin> per slot, which is the
first 844 bytes of that slot's record in F<sdslot.dat>. Copy it over Vita3K's folder to use it.

The SLOTs say which slot of the Vita save goes into slot 0, 1 and 2 of the new one, so that the
save to test can be put first in the save dialog; by default each keeps its place. The data files
lose the bytes after the length their header gives, which the Vita leaves over from earlier,
longer saves. The Vita's F<sce_sys/_safemem.dat> becomes F<sce_sys/safemem.dat>; F<param.sfo>,
F<keystone> and F<sealedkey> are left out, because Vita3K uses none of them.

A save written after the last map of the game was won is a clear save: loading it starts new
game plus, with a reward screen, the carry-over and a new Admiral's name, instead of the
strategy map (C<SaveLoad.LoadedInheritData>). With C<--reopen-last-map>, such saves lose the
record that the last map was won (17-3, or 17-4 on 史, see C<Utils.IsGameClear>), so that they
load like any other save, with every other map won, right before the ending. Other saves stay
the same, and the names of the data files that were changed are printed.

=cut

run();

sub run {
    my ( $opt, $usage ) = describe_options(
        "%c %o VITA_SAVE VITA3K_SAVE [SLOT ...]",
        [ "reopen-last-map", "turn clear saves into saves right before the last map" ],
        [ "help", "show this", { shortcircuit => 1 } ],
    );
    if ( $opt->help ) { print $usage->text; return }
    my ( $vita_save, $vita3k_save, @slots ) = @ARGV;
    die $usage->text                    if not $vita3k_save;
    die "$vita3k_save exists already\n" if -e $vita3k_save;
    my %files = vita3k_files( $vita_save, @slots );
    reopen_last_map( \%files ) if $opt->reopen_last_map;
    io->file("$vita3k_save/$_")->assert->print( $files{$_} ) for sort keys %files;
    return;
}

sub vita3k_files ( $vita_save, @slots ) {
    my $slot_records = io->file("$vita_save/sce_sys/sdslot.dat")->all;
    die "$vita_save/sce_sys/sdslot.dat doesn't start with SDSL\n"
      if substr( $slot_records, 0, 4 ) ne "SDSL";
    @slots = slots_with_data($vita_save) if not @slots;
    my %files;
    my $safe_memory = io->file("$vita_save/sce_sys/_safemem.dat");
    $files{"sce_sys/safemem.dat"} = $safe_memory->all if $safe_memory->exists;
    for my $new_slot ( 0 .. $#slots ) {
        $files{"SlotParam_$new_slot.bin"} = slot_param( $slot_records, $slots[$new_slot] );
        my $data = io->file( sprintf "%s/data%04d.bin", $vita_save, $slots[$new_slot] )->all;
        $files{ sprintf "data%04d.bin", $new_slot } = without_stale_bytes($data);
    }
    return %files;
}

sub slots_with_data ($vita_save)    #
{ map /\Adata(\d{4})\.bin\z/ ? $1 + 0 : (), sort map $_->filename, io->dir($vita_save)->all_files }

# Takes the slot's record from sdslot.dat, which is laid out like Vita3K's
# SceAppUtilSaveDataSlotParam (844 bytes) and padded to 0x400 bytes, after a header of that size.
sub slot_param ( $slot_records, $slot ) {
    my $start = 0x400 * ( $slot + 1 );
    die "sdslot.dat has no record for slot $slot\n"
      if $start + 844 > length $slot_records
      or substr( $slot_records, $start, 844 ) eq "\0" x 844;
    return substr $slot_records, $start, 844;
}

sub without_stale_bytes ($data) {
    die "a data file doesn't start with SVGM\n" if substr( $data, 0, 4 ) ne "SVGM";
    my $length = 8 + unpack "V", substr $data, 4, 4;
    die "a data file is shorter than its header says\n" if length $data < $length;
    return substr $data, 0, $length;
}

sub reopen_last_map ($files) {
    for my $name ( grep /\Adata\d{4}\.bin\z/, sort keys $files->%* ) {
        my $xml       = substr $files->{$name}, 8;
        my $last_map  = $xml =~ m{<_difficult>SHI</_difficult>} ? 4 : 3;
        my $map_clear = qr{<mem_mapclear>(?:(?!</mem_mapclear>).)*?<_maparea_id>17</_maparea_id>
          <_mapinfo_no>$last_map</_mapinfo_no>.*?</mem_mapclear>}sx;
        next if not $xml =~ s/$map_clear//;
        $files->{$name} = "SVGM" . pack( "V", length $xml ) . $xml;
        print "$name: reopened 17-$last_map\n";
    }
    return;
}
