# Tests vita_save_to_vita3k.pl, which turns the game's save from a Vita into a save folder for
# Vita3K, on made-up Vita saves with three slots.
use Test2::V0;
use strictures 2;
use experimental qw( signatures postderef );
use utf8;
use Capture::Tiny 'capture';
use File::Temp 'tempdir';
use IO::All -binary;
use Path::Tiny 'path';

run();
done_testing;

sub run {
    my $temp      = tempdir( CLEANUP => 1 );
    my $vita_save = make_vita_save( "$temp/vita", "slot 0", "slot 1", "slot 2" );
    test_default_order( $vita_save, "$temp/same-order" );
    test_chosen_order( $vita_save, "$temp/chosen-order" );
    test_existing_target($vita_save);
    test_missing_slot_record( $vita_save, "$temp/empty-record",   3 );
    test_missing_slot_record( $vita_save, "$temp/missing-record", 4 );
    test_reopen_last_map("$temp/clear");
    return;
}

# Slot N's data file holds the Nth data given, followed by stale bytes the header doesn't count,
# and its record in sdslot.dat holds "title N" where the title goes. Slot 3 has an empty record,
# as unused slots have on a Vita, and slot 4 has none.
sub make_vita_save ( $dir, @slot_data ) {
    my $records = "SDSL" . "\0" x 0x3fc;
    for my $slot ( 0 .. 2 ) {
        io->file( sprintf "%s/data%04d.bin", $dir, $slot )
          ->assert->print( data_file( $slot_data[$slot] ) . "stale $slot" );
        $records .= pack "a1024", "\0" x 4 . "title $slot";
    }
    io->file("$dir/sce_sys/sdslot.dat")->assert->print( $records . "\0" x 0x400 );
    io->file("$dir/sce_sys/_safemem.dat")->print( "\0" x 0x10000 );
    io->file("$dir/sce_sys/sealedkey")->print("key");
    return $dir;
}

sub data_file ($data) { "SVGM" . pack( "V", length $data ) . $data }

sub test_default_order ( $vita_save, $target ) {
    convert( $vita_save, $target );
    is [ files_in($target) ],
      [
        qw( SlotParam_0.bin SlotParam_1.bin SlotParam_2.bin ),
        qw( data0000.bin data0001.bin data0002.bin sce_sys/safemem.dat ),
      ],
      "the Vita3K save has the data files, their slot params and the safe memory";
    is io->file("$target/data0001.bin")->all, data_file("slot 1"),
      "data files lose their stale bytes";
    is io->file("$target/SlotParam_1.bin")->all, pack( "a844", "\0" x 4 . "title 1" ),
      "a slot param is the first 844 bytes of the slot's record in sdslot.dat";
    is length io->file("$target/sce_sys/safemem.dat")->all, 0x10000, "the safe memory is copied";
    return;
}

sub convert ( $vita_save, $target, @arguments ) {
    my ( $stdout, $stderr, $exit ) =
      capture { system $^X, "vita_save_to_vita3k.pl", $vita_save, $target, @arguments };
    is [ $exit, $stderr ], [ 0, "" ], "the conversion to $target runs without errors";
    return $stdout;
}

sub files_in ($dir)    #
{ sort map path( $_->name )->relative($dir)->stringify, io->dir($dir)->All_Files }

sub test_chosen_order ( $vita_save, $target ) {
    convert( $vita_save, $target, 2, 0 );
    is io->file("$target/data0000.bin")->all, data_file("slot 2"),
      "slot 0 gets the first slot given";
    is io->file("$target/SlotParam_0.bin")->all, pack( "a844", "\0" x 4 . "title 2" ),
      "slot 0 gets the slot param of the first slot given";
    is io->file("$target/data0001.bin")->all, data_file("slot 0"),
      "slot 1 gets the second slot given";
    is [ files_in($target) ],
      [qw( SlotParam_0.bin SlotParam_1.bin data0000.bin data0001.bin sce_sys/safemem.dat )],
      "slots that weren't given are left out";
    return;
}

sub test_existing_target ($vita_save) {
    my ( $stdout, $stderr, $exit ) =
      capture { system $^X, "vita_save_to_vita3k.pl", $vita_save, $vita_save };
    like $stderr, qr/exists already/, "an existing folder isn't overwritten";
    return;
}

sub test_missing_slot_record ( $vita_save, $target, $slot ) {
    my ( $stdout, $stderr, $exit ) =
      capture { system $^X, "vita_save_to_vita3k.pl", $vita_save, $target, 0, $slot };
    like $stderr, qr/no record for slot $slot/,
      "slot $slot without a record in sdslot.dat stops the conversion";
    return;
}

# Slot 0 is a clear save on 丁, whose last map is 17-3, slot 1 one on 史, whose last map is
# 17-4, and slot 2 a save in the middle of the game.
sub test_reopen_last_map ($dir) {
    my $vita_save = make_vita_save(
        "$dir/vita",
        save_xml( TEI => [ 17, 2 ], [ 17, 3 ] ),
        save_xml( SHI => [ 17, 3 ], [ 17, 4 ] ),
        save_xml( TEI => [ 16, 3 ], [ 17, 1 ] ),
    );
    my $output = convert( $vita_save, "$dir/vita3k", "--reopen-last-map" );
    is $output, "data0000.bin: reopened 17-3\ndata0001.bin: reopened 17-4\n",
      "the clear saves are named";
    is io->file("$dir/vita3k/data0000.bin")->all, data_file( save_xml( TEI => [ 17, 2 ] ) ),
      "on 丁, the clear save loses the win of 17-3";
    is io->file("$dir/vita3k/data0001.bin")->all, data_file( save_xml( SHI => [ 17, 3 ] ) ),
      "on 史, the clear save loses the win of 17-4";
    is io->file("$dir/vita3k/data0002.bin")->all,
      data_file( save_xml( TEI => [ 16, 3 ], [ 17, 1 ] ) ),
      "a save that isn't a clear save stays the same";
    return;
}

sub save_xml ( $difficulty, @maps_won ) {
    return
        "<member_datas><mem_basic><_difficult>$difficulty</_difficult></mem_basic>"
      . join( "", "<mem_mapclears>", map( map_clear( $_->@* ), @maps_won ), "</mem_mapclears>" )
      . "</member_datas>";
}

sub map_clear ( $area, $map ) {
    return
        "<mem_mapclear><_cleared>true</_cleared><_maparea_id>$area</_maparea_id>"
      . "<_mapinfo_no>$map</_mapinfo_no><_rid>$area$map</_rid><_state>Cleard</_state>"
      . "</mem_mapclear>";
}
