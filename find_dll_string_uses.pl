# Lists where the decompiled game code uses the C# strings that kc.po translates, to check a
# translation of an Assembly-CSharp.dll string against every screen that shows it.
use 5.020;
use strictures 2;
use experimental qw( signatures postderef );
use utf8;
use Encode 'decode';
use Getopt::Long::Descriptive;
use IO::All -binary;
use JSON::MaybeXS;
use Locale::PO;
use lib ".";
use dll_us_heap 'metadata_layout';

=encoding utf8

=head1 NAME

find_dll_string_uses.pl - show where the game's code uses the translated strings of
Assembly-CSharp.dll

=head1 SYNOPSIS

    perl find_dll_string_uses.pl --source ../kancolle-kai-decompile-source \
      --source ../BD-6Kr/Assembly-CSharp 4571819 旗艦
    perl find_dll_string_uses.pl --source ../kancolle-kai-decompile-source

Each C# string that C<kc.po> translates is one entry in the string heap of
Assembly-CSharp.dll, and every place in the code that uses the same literal reads that entry. So
a translation fitted to one screen also shows on the others. Run this before changing such a
translation.

With arguments, it prints each translated DLL entry whose heap offset (the number in its
context, such as C<Assembly-CSharp.dll|4571819>) or Japanese text equals one of them, with every
place in the code that uses it. Without arguments, it prints the entries used in more than one
source file, then those found nowhere.

It needs decompiled C# source of Assembly-CSharp.dll, given with C<--source>, which can be
repeated. Two decompiles on GitHub complement each other: johndpope/kancolle-kai-decompile-source
keeps format strings as the DLL has them, but leaves the bodies of coroutines undecompiled, while
the C<Assembly-CSharp> folder of syncsyncsynchalt/BD-6Kr has the coroutines, but turns format
strings into interpolated ones, whose text differs from the DLL's.

Strings that a method returns reach every caller of that method, which this doesn't follow, so
also look at the callers of the methods it lists.

With the original Assembly-CSharp.dll (C<--dll>, by default where the workspace keeps it), it
also tells for each entry which metadata heap it lies in. The code reads only the strings of the
C<#US> heap. Entries in the C<#Blob> heap are the values of constants, which the compiler copied
into the C<#US> heap for the code that uses them, or of attributes such as C<[Header]>, which
only the Unity editor shows.

=cut

run();

sub run {
    my ( $opt, $usage ) = describe_options(
        "%c %o [heap offset or Japanese text ...]",
        [ "source=s@", "folder of decompiled C# of Assembly-CSharp.dll", { required => 1 } ],
        [ "po=s",      "translation file",                               { default  => "kc.po" } ],
        [
            "dll=s",
            "the original Assembly-CSharp.dll",
            { default => "../kc_original/repatch/PCSG00684/Media/Managed/Assembly-CSharp.dll" }
        ],
        [ "help", "show this", { shortcircuit => 1 } ],
    );
    if ( $opt->help ) { print $usage->text; return }
    binmode STDOUT, ":encoding(UTF-8)";
    my @queries = map decode( "UTF-8", $_ ), @ARGV;
    my @entries = translated_dll_entries( $opt->po );
    add_heaps( $opt->dll, @entries ) if -f $opt->dll;
    my $places = literal_places( $opt->source->@* );
    if (@queries) {
        print_entry( $_, $places->{ $_->{msgid} } ) for matching_entries( \@entries, @queries );
    }
    else { print_summary( \@entries, $places ) }
    return;
}

# Entries marked ---------- take the translation of the generic entry with the same msgid.
sub translated_dll_entries ($po_file) {
    my @pos = Locale::PO->load_file_asarray( $po_file, "UTF-8" )->@*;
    my ( %generic, @entries );
    for my $po (@pos) {
        my ( $ctxt, $msgid, $msgstr ) = map $po->dequote( $_ // "" ) // "", $po->msgctxt,
          $po->msgid, $po->msgstr;
        $generic{$msgid} = $msgstr if $ctxt =~ /generic translation/;
        push @entries, { offset => $1, ctxt => $ctxt, msgid => $msgid, msgstr => $msgstr }
          if $ctxt =~ /^Assembly-CSharp\.dll\|(\d+)$/;
    }
    $_->{msgstr} = $generic{ $_->{msgid} } // "" for grep $_->{msgstr} =~ /----------/, @entries;
    return grep length $_->{msgstr}, @entries;
}

sub add_heaps ( $dll, @entries ) {
    my $layout  = metadata_layout( io($dll)->all );
    my $streams = $layout->{streams};
    for my $entry (@entries) {
        ( $entry->{heap} ) = grep {
            my $start = $layout->{metadata} + $streams->{$_}{offset};
            $entry->{offset} >= $start and $entry->{offset} < $start + $streams->{$_}{size}
        } sort keys $streams->%*;
    }
    return;
}

# Returns the places of each string literal, keyed by its unescaped text. Verbatim (@"…") and
# interpolated ($"…") strings are skipped, and char literals are matched only so that a '"' in
# one doesn't start a string.
sub literal_places (@roots) {
    my %places;
    for my $root (@roots) {
        for my $file ( grep /\.cs$/, map $_->name, io($root)->All_Files ) {
            my ( $class, $member ) = ( "", "" );
            my @lines = split /\n/, decode "UTF-8", io($file)->all;
            for my $number ( 1 .. @lines ) {
                my $line = $lines[ $number - 1 ];
                $class  = $1 if $line =~ /\b(?:class|struct)\s+(\w+)/;
                $member = $1 if $line =~ /^ \t{1,2} (?: (?:public|private|protected|internal|static
                  |override|virtual|sealed) \s+ )+ [\w<>\[\],.\ ]+? \s (\w+) \s* \( /x;
                while ( $line =~
                    /'(?:[^'\\]|\\.)*'|\$"(?:[^"\\]|\\.)*"|@"(?:[^"]|"")*"|"((?:[^"\\]|\\.)*)"/g )
                {
                    next if not defined $1;
                    push $places{ unescape_csharp( $1, "$file:$number" ) }->@*,
                      {
                        root   => $root,
                        file   => $file =~ s/^\Q$root\E[\\\/]?//r,
                        line   => $number,
                        member => "$class.$member",
                        code   => $line =~ s/^\s+//r
                      };
                }
            }
        }
    }
    return \%places;
}

# The decompilers only write the escapes \" \\ \b \n \r \t and \uXXXX, all of which JSON shares.
sub unescape_csharp ( $literal, $where ) {
    state $json = JSON::MaybeXS->new( allow_nonref => 1, relaxed => 1 );
    my $text = eval { $json->decode(qq("$literal")) };
    die "can't unescape the string at $where: $@" if not defined $text;
    return $text;
}

sub matching_entries ( $entries, @queries ) {
    my %wanted = map +( $_ => 1 ), @queries;
    return grep +( $wanted{ $_->{offset} } or $wanted{ $_->{msgid} } ), $entries->@*;
}

sub print_entry ( $entry, $places ) {
    print described($entry), "\n";
    print "    not read by the code, only #US strings are\n" if not code_reads($entry);
    print "    found nowhere\n"                              if not $places;
    print "    $_->{file}:$_->{line} $_->{member} ($_->{root})\n        $_->{code}\n"
      for ( $places // [] )->@*;
    print "\n";
    return;
}

sub described ($entry) {
    my $heap = $entry->{heap} ? " ($entry->{heap})" : "";
    return join "", "$entry->{ctxt}$heap  ", quoted( $entry->{msgid} ), " -> ",
      quoted( $entry->{msgstr} );
}

sub quoted ($text) { '"' . ( $text =~ s/\n/\\n/gr ) . '"' }

# Without --dll the heap is unknown, and the entry counts as read.
sub code_reads ($entry) { ( $entry->{heap} // "#US" ) eq "#US" }

sub print_summary ( $entries, $places ) {
    my ( @shared, @nowhere, @unread );
    for my $entry ( $entries->@* ) {
        if ( not code_reads($entry) ) { push @unread, $entry; next }
        my %files = map +( $_->{file} => 1 ), ( $places->{ $entry->{msgid} } // [] )->@*;
        push @nowhere, $entry if not keys %files;
        push @shared, [ scalar( keys %files ), $entry, [ sort keys %files ] ]
          if keys %files > 1;
    }
    printf "%d translated DLL entries: %d used in more than one source file, %d found nowhere,"
      . " %d not read by the code\n", scalar( $entries->@* ), scalar(@shared), scalar(@nowhere),
      scalar(@unread);
    for ( sort { $b->[0] <=> $a->[0] or $a->[1]{offset} <=> $b->[1]{offset} } @shared ) {
        my ( $count, $entry, $files ) = $_->@*;
        print "\n$count files  ", described($entry), "\n";
        print "    $_\n" for $files->@*;
    }
    print_list( "found nowhere",        @nowhere );
    print_list( "not read by the code", @unread );
    return;
}

sub print_list ( $title, @entries ) {
    print "\n$title:\n";
    print "    ", described($_), "\n" for @entries;
    return;
}
