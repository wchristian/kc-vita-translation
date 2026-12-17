# Lists the translations in kc.po that Claude made or changed and that still need a look in the
# game or a review by a human, as their translator comments record it.
use 5.020;
use strictures 2;
use experimental qw( signatures postderef );
use utf8;
use Getopt::Long::Descriptive;
use Locale::PO;

=encoding utf8

=head1 NAME

list_unchecked_translations.pl - list Claude's translations in kc.po that nobody has seen in
the game or reviewed yet

=head1 SYNOPSIS

    perl list_unchecked_translations.pl
    perl list_unchecked_translations.pl --unseen

Every change Claude makes to a translation in C<kc.po> gets a translator comment line with the
date and what was done. Checks of the entry add lines of their own below it, and no line is ever
removed:

    # Claude 2026-12-15: added a leading space, because the strategy map's date joins it to the
    # year (StrategyUpperInfo.UpdateDayLabel)
    # AI-REPLACED-HUMAN, was "Year"
    # Claude 2026-12-16: seen in Vita3K, strategy map
    # Mithaldu 2026-12-17: reviewed
    msgctxt "Assembly-CSharp.dll|4571813"

Each of Claude's changes says what it replaced, so that a search finds each kind:
C<AI-REPLACED-HUMAN, was "…"> for a human's translation, C<AI-REPLACED-AI, was "…"> for one of
Claude's own, and C<AI-ADDED, was untranslated> for an entry that had no translation. This
lists the changes that lack such a marker first.

A line that starts with a name and a date, and whose text starts with neither C<seen> nor
C<reviewed>, records a change. C<seen in Vita3K> or C<seen on a Vita>, followed by the screen,
records that the text was looked at in the game, by a person or in Claude's screenshots. Only a
human writes C<reviewed>, for the wording.

An entry is unseen while no C<seen> line follows its latest change, and unreviewed while its
latest change is Claude's and no human's C<reviewed> line follows it. So a new change makes the
entry unseen again by itself.

This prints the unseen entries, then the unreviewed ones, each with its context, Japanese text,
translation and latest change.

=cut

run();

sub run {
    my ( $opt, $usage ) = describe_options(
        "%c %o",
        [ "po=s",       "translation file", { default => "kc.po" } ],
        [ "unseen",     "list only the unseen entries" ],
        [ "unreviewed", "list only the unreviewed entries" ],
        [ "help",       "show this", { shortcircuit => 1 } ],
    );
    if ( $opt->help ) { print $usage->text; return }
    binmode STDOUT, ":encoding(UTF-8)";
    my @entries  = claude_entries( $opt->po );
    my @unmarked = grep $_->{unmarked}->@*, @entries;
    print_group( "Changed by Claude without an AI-ADDED or AI-REPLACED-* marker", @unmarked )
      if @unmarked;
    my $show_both = not( $opt->unseen or $opt->unreviewed );
    print_group( "Not seen in the game yet", grep !$_->{seen}, @entries )
      if $show_both or $opt->unseen;
    print_group( "Not reviewed by a human yet", grep !$_->{reviewed}, @entries )
      if $show_both or $opt->unreviewed;
    return;
}

sub claude_entries ($po_file) {
    my @entries;
    for my $po ( Locale::PO->load_file_asarray( $po_file, "UTF-8" )->@* ) {
        # Each dated line starts a record, and the lines after it continue its text.
        my @records = split /\n(?=\S+ \d{4}-\d\d-\d\d: )/, $po->comment // "";
        next if not grep /^Claude \d{4}-\d\d-\d\d:/, @records;
        my $ctxt = $po->dequote( $po->msgctxt // "" );
        push @entries,
          { ctxt => $ctxt, msgid => $po->msgid, msgstr => $po->msgstr, check_state(@records) };
    }
    return @entries;
}

# Walks the records in order, so that each change resets what the checks before it said.
sub check_state (@records) {
    my ( %state, @unmarked );
    for my $record (@records) {
        next if not $record =~ /^(\S+) \d{4}-\d\d-\d\d: (.*)/;
        my ( $who, $text ) = ( $1, $2 );
        if    ( $text =~ /^seen\b/ )                          { $state{seen}     = 1 }
        elsif ( $text =~ /^reviewed\b/ and $who ne "Claude" ) { $state{reviewed} = 1 }
        else {
            %state = ( latest => $record, seen => 0, reviewed => $who ne "Claude" );
            push @unmarked, $record
              if $who eq "Claude" and $record !~ /\bAI-(ADDED|REPLACED-HUMAN|REPLACED-AI)\b/;
        }
    }
    return %state, unmarked => \@unmarked;
}

sub print_group ( $title, @entries ) {
    say "$title: ", scalar @entries;
    for my $entry (@entries) {
        ( my $latest = $entry->{latest} ) =~ s/\n/\n    /g;
        say "  $entry->{ctxt}\n    $entry->{msgid} => $entry->{msgstr}\n    $latest";
    }
    return;
}
