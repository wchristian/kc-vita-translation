use 5.020;
use strictures 2;
use experimental qw( signatures postderef );
use Feature::Compat::Try;
use FindBin '$Bin';
use Getopt::Long::Descriptive;
use IO::All -binary;
use IPC::Run3 'run3';
use List::Util qw( max pairs pairkeys sum0 );
use POSIX qw( ceil strftime );

=head1 NAME

_build_translation_patch.pl - build the translation patch, and install it if asked

=head1 SYNOPSIS

    perl _build_translation_patch.pl [options] [-- translate_utf8_binary.pl options]

      --remote-host HOST   run the UnityEX steps on this Windows machine over SSH
      --remote-dir DIR     the build folder there, as that machine sees it
      --remote-share DIR   the same folder as seen from here, through a network share
      --ssh PATH           the ssh program (default: ssh)
      --vita3k-ux0 DIR     install the build into Vita3K, whose ux0 folder this is
      --vita3k-patch DIR   Vita3K's patch folder, needed with --vita3k-ux0
      --vita3k-copy SHARE=DIR
                           then copy that install into a portable Vita3K on another
                           machine, given as the shared folder of its Vita3K.exe and
                           the same folder as that machine sees it, for example
                           //buildbox/D/vita3k=D:/vita3k (can be given several times)
      --vita3k-try SHARE=DIR
                           the same, but only warn if that fails
      --vita DIR           copy the build onto a Vita, into the game's rePatch folder,
                           for example E:/rePatch/PCSG00684
      --help               show this

It runs all build steps without asking anything, each with its own log in F<../build_logs/>,
and stops at the first step that fails, showing the end of its log. It also prints an estimate
of the time left, based on how long each step took in the build before, and on the longest each
step has taken, because the font and texture steps skip their work when nothing changed.

The result is in F<../kc_translation_mod_candidate/repatch/PCSG00684>. F<report_label_overflow>
lists the translated UI labels whose text doesn't fit them in the game, and the build ends with
its summary line. When
F<../kc_original_unpack> doesn't exist yet, the build first unpacks the game into it, which
takes several minutes.

=head2 Running UnityEX on another machine

The steps that unpack and import asset files run UnityEX, which opens a window for each asset
file. To keep those windows off your desktop, they can run on another Windows machine over
SSH instead. Its build folder (C<--remote-dir>, such as C<D:/kc-build>) must hold
F<kc_original/> and F<unity_tools/> as the folder above this checkout does, and Perl with the
modules from the F<cpanfile> must be on its PATH. The build mirrors each step's input and output
through a network share of that folder (C<--remote-share>, such as C<//buildbox/D/kc-build>)
with robocopy, and copies the step's script into a F<kc-vita-translation/> folder there.

=head2 Installing into Vita3K

Vita3K maps the game folder straight to F<ux0/app/PCSG00684> and ignores F<ux0/patch>, so
C<--vita3k-ux0> copies the build over the game there. Before that, it copies the untouched files
from F<../kc_original/repatch/PCSG00684> over it, which undoes the build installed before. To
get the untouched game back, copy only those. Vita3K must not be running during the build.

In Vita3K, the C# strings of F<Assembly-CSharp.dll> also get their full translations instead of
the squeezed ones the Vita patch has: F<grow_dll_strings.pl> writes them into the installed DLL
and writes F<PCSG00684_kc-vita-translation.txt> into Vita3K's patch folder (C<--vita3k-patch>),
which points the game's code at them. To get the untouched game back, delete that file too.

C<--vita3k-copy> and C<--vita3k-try> then mirror the installed game and the patch file
into F<portable/fs/ux0/app/PCSG00684> and F<portable/patch> of a portable Vita3K on another
Windows machine, through a network share of its folder. Before that, they close the Vita3K that
runs from that folder there, over SSH, because its open files can't be replaced; other Vita3Ks
there stay open. The machine is the host of the share, and its shell may be cmd or PowerShell.

=cut

sub timestamp;

my ( $OPT, $LOGS );

run();

sub run {
    ( $OPT, my $usage ) = describe_options(
        "perl _build_translation_patch.pl %o",
        [ "remote-host=s",  "run the UnityEX steps on this Windows machine over SSH" ],
        [ "remote-dir=s",   "the build folder there, as that machine sees it" ],
        [ "remote-share=s", "the same folder as seen from here, through a network share" ],
        [ "ssh=s",          "the ssh program", { default => "ssh" } ],
        [ "vita3k-ux0=s",   "install the build into Vita3K, whose ux0 folder this is" ],
        [ "vita3k-patch=s", "Vita3K's patch folder, needed with --vita3k-ux0" ],
        [ "vita3k-copy=s@", "then copy it into another machine's Vita3K", { default => [] } ],
        [ "vita3k-try=s@",  "the same, but only warn if that fails",      { default => [] } ],
        [ "vita=s",         "copy the build onto a Vita, into the game's rePatch folder" ],
        [ "help",           "show this", { shortcircuit => 1 } ],
    );
    print( $usage->text ), exit if $OPT->help;
    die "--remote-host needs --remote-dir and --remote-share\n"
      if $OPT->remote_host and not( $OPT->remote_dir and $OPT->remote_share );
    die "--vita3k-ux0 needs --vita3k-patch\n"
      if $OPT->vita3k_ux0 and not $OPT->vita3k_patch;
    my @copies = ( map( [ $_, 0 ], $OPT->vita3k_copy->@* ), map [ $_, 1 ], $OPT->vita3k_try->@* );
    die "--vita3k-copy and --vita3k-try need --vita3k-ux0\n"
      if @copies and not $OPT->vita3k_ux0;
    assert_vita3k_closed() if $OPT->vita3k_ux0;

    chdir $Bin;
    $LOGS = "../build_logs";
    io->dir($LOGS)->mkpath;
    my @steps = (
        translate_utf8_binary   => local_step( "translate_utf8_binary", @ARGV ),
        modify_fonts_and_inject => local_step("modify_fonts_and_inject"),
        report_label_overflow   => local_step("report_label_overflow"),
        mod_textures            => local_step("mod_textures"),
        copy_unmodded_files     => local_step("copy_unmodded_files"),
        import_files_to_assets  => unityex_step(
            "import_files_to_assets", "kc_original_unpack_modded" => "kc_translation_mod_candidate"
        ),
        move_transforms => local_step("move_transforms"),
    );
    unshift @steps,
      unpack_original_files => unityex_step( "unpack_original_files", undef, "kc_original_unpack" )
      if not -d "../kc_original_unpack";
    push @steps, install_into_vita3k => \&install_into_vita3k if $OPT->vita3k_ux0;
    push @steps, map vita3k_copy_step( $_->@* ), @copies;
    push @steps, vita_copy => local_step( "vita_copy", $OPT->vita ) if $OPT->vita;

    my $start = time;
    run_steps(@steps);
    print timestamp(), " ", io("$LOGS/report_label_overflow.log")->all;
    say timestamp(), " build done in ", minutes( time - $start );
    return;
}

sub assert_vita3k_closed {
    run3 [ "tasklist", "/FI", "IMAGENAME eq Vita3K.exe", "/NH" ], \undef, \my $tasks;
    die "Vita3K is running. Close it before installing the build into it.\n"
      if $tasks =~ /Vita3K\.exe/i;
    return;
}

# Runs the steps, given as name => sub pairs, with a fresh log per step, and prints an estimate
# of the time left. timings.txt keeps the last and the longest duration of each step, because
# the font and texture steps skip their work when their input hasn't changed, so a build that
# has to redo it takes longer than the one before.
sub run_steps (@steps) {
    my $timings_file = "$LOGS/timings.txt";
    my %timings      = map timing($_), -e $timings_file ? io($timings_file)->chomp->slurp : ();
    my @left         = pairkeys @steps;
    for my $step ( pairs @steps ) {
        my ( $name, $action ) = $step->@*;
        say timestamp(), " $name", estimate( map $timings{$_}, @left );
        my $log = "$LOGS/$name.log";
        io($log)->print("");
        my $start = time;
        $action->($log);
        my $seconds = time - $start;
        $timings{$name} = [ $seconds, max $seconds, ( $timings{$name} // [] )->[-1] // 0 ];
        shift @left;
        io($timings_file)->print( timings_text(%timings) );
    }
    return;
}

# A line of timings.txt: the step's name, how long it took last time, and the longest it took.
sub timing ($line) {
    my ( $name, @seconds ) = split /\t/, $line;
    return $name => \@seconds;
}

sub estimate (@timings) {
    return " (no time estimate before the first full build)" if grep !defined, @timings;
    my $last    = sum0 map $_->[0], @timings;
    my $longest = sum0 map $_->[1] // $_->[0], @timings;
    my $text    = sprintf "about %s left, done around %s", minutes($last), clock($last);
    $text .= sprintf "; up to %s, around %s, if fonts or textures have to be rebuilt",
      minutes($longest), clock($longest)
      if minutes($longest) ne minutes($last);
    return " ($text)";
}

sub clock ($seconds) { strftime "%H:%M", localtime time + $seconds }

sub timings_text (%timings)    #
{ join "", map join( "\t", $_, $timings{$_}->@* ) . "\n", sort keys %timings }

sub minutes ($seconds) { ceil( $seconds / 60 ) . " min" }

sub timestamp { strftime "%H:%M:%S", localtime }

sub unityex_step ( $script, $input, $output ) {
    return local_step($script) if not $OPT->remote_host;
    return sub ($log) {
        robocopy( $log, win_path("../$input"), remote_path($input), "/MIR" ) if $input;
        robocopy( $log, win_path("."), remote_path("kc-vita-translation"),
            "$script.pl", "countdown.pm" );
        my $dir = ( $OPT->remote_dir . "/kc-vita-translation" ) =~ tr{/}{\\}r;
        run_or_die( $log, $OPT->ssh, "-o", "BatchMode=yes", $OPT->remote_host,
            qq[cmd /c "cd /d $dir && perl $script.pl"] );
        robocopy( $log, remote_path($output), win_path("../$output"), "/MIR" );
        return;
    };
}

sub local_step ( $script, @options ) {
    sub ($log) { run_or_die( $log, "perl", "$script.pl", @options ) }
}

sub install_into_vita3k ($log) {
    assert_vita3k_closed();
    my $game = vita3k_game();
    die "$game doesn't exist. Install the game in Vita3K first.\n" if not -d $game;
    robocopy( $log, win_path("../kc_original/repatch/PCSG00684"), win_path($game), "/E" );
    robocopy( $log, win_path("../kc_translation_mod_candidate/repatch/PCSG00684"),
        win_path($game), "/E" );
    io->dir( $OPT->vita3k_patch )->mkpath;
    run_or_die( $log, "perl", "grow_dll_strings.pl", "--dll",
        "$game/Media/Managed/Assembly-CSharp.dll",
        "--patch-file", $OPT->vita3k_patch . "/PCSG00684_kc-vita-translation.txt" );
    return;
}

sub vita3k_game { $OPT->vita3k_ux0 . "/app/PCSG00684" }

sub vita3k_copy_step ( $target, $optional ) {
    my ( $share, $dir ) = split /=/, $target, 2;
    my ($host) = $share =~ m{\A//([^/]+)/};
    die "a Vita3K to copy into must be given as SHARE=DIR, such as //buildbox/D/vita3k=D:/vita3k,"
      . " not $target\n"
      if not $host or not $dir;
    my $copy = sub ($log) {
        close_remote_vita3k( $log, $host, $dir );
        my $portable = "$share/portable" =~ tr{/}{\\}r;
        robocopy( $log, win_path( vita3k_game() ), "$portable\\fs\\ux0\\app\\PCSG00684", "/MIR" );
        robocopy( $log, win_path( $OPT->vita3k_patch ),
            "$portable\\patch", "PCSG00684_kc-vita-translation.txt" );
        return;
    };
    return "copy_into_vita3k_on_$host" => $copy if not $optional;
    return "copy_into_vita3k_on_$host" => sub ($log) {
        try { $copy->($log) }
        catch ($error) {
            warn "WARNING: not installed into Vita3K on $host, so it runs an older build:$error"
        }
        return;
    };
}

# Retries, because looking up the machine's name on the local network fails now and then.
sub close_remote_vita3k ( $log, $host, $dir ) {
    my $exe = "$dir/Vita3K.exe" =~ tr{/}{\\}r;
    my $command =
        qq[powershell -NoProfile -Command "Get-Process Vita3K -ErrorAction SilentlyContinue]
      . qq[ | Where-Object Path -eq '$exe' | Stop-Process; Start-Sleep 2"];
    for my $wait ( 1, 2, 4, 8, 0 ) {
        return
          if not run_logged( $log, $OPT->ssh, qw( -o BatchMode=yes -o ConnectTimeout=10 ),
            $host, $command );
        die failure( $log, "closing Vita3K on $host failed" ) if not $wait;
        sleep $wait;
    }
    return;
}

sub win_path ($path) {
    $path = io($path)->absolute->pathname;
    $path = Cygwin::posix_to_win_path($path) if $^O eq "cygwin";
    return $path =~ tr{/}{\\}r;
}

sub remote_path ($relative) { ( $OPT->remote_share . "/$relative" ) =~ tr{/}{\\}r }

# robocopy's exit codes below 8 mean success: they say whether files were copied or deleted.
sub robocopy ( $log, $from, $to, @options ) {
    my $exit =
      run_logged( $log, "robocopy", $from, $to, @options, qw( /R:2 /W:2 /MT:8 /NP /NFL /NDL ) );
    die failure( $log, "robocopy from $from to $to failed with exit code $exit" ) if $exit >= 8;
    return;
}

sub run_or_die ( $log, @command ) {
    my $exit = run_logged( $log, @command );
    die failure( $log, "'@command' failed with exit code $exit" ) if $exit;
    return;
}

sub run_logged ( $log, @command ) {
    die "can't open $log: $!" unless    #
      open my $log_handle, ">>", $log;
    run3 \@command, \undef, $log_handle, $log_handle;
    return $? >> 8;
}

sub failure ( $log, $message ) {
    my @lines = io($log)->slurp;
    my $tail  = join "", @lines[ ( @lines > 20 ? -20 : -@lines ) .. -1 ];
    return "\n$message. End of $log:\n\n$tail\n";
}
