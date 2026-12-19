=head1 TODO THINGS

- Operations button menu untranslated.
- Options menu untranslated.
- operations and strategy screens have a bunch of untranslated texts
- some textures have weird red background (dock empty message) or
  pink (formations in battle, Diamond, Double Line)
- Strategy is too wide. Choose is too wide.
- extend the dictionaries for utf8+16 translation and give them more options and
  logic
- speed up application of dictionaries to binary files by cleaning out the
  unpack dir and using cygwin/find to prefilter more
- add a flag to the dictionary so strings used multiple times are numbered in
  patch creation so they can be matched against the output of the patch builder
  to find which ingame string is in which data file
- extract japanese strings for the dictionaries from the original files
- create a dictionary for xml translations, so english XMLs can be built from JP
- combine all dictionaries
- maybe set up a way to generate xdelta patches so the distributed translation
  patch can be smaller
- figure out certain strings that are in csharp.dll, but aren't exposed by the
  decompiler, like compass fairy strings: "ばんをまわしてね"
- on the "repair costs" screen the number of days it takes to repair overlaps
  the "days" character
- weigh anchor in the ring menu needs to be changed to Sortie!
- turn end button in ring menu needs to be End Turn

wtf is a monobehavior, is the file format described? found mention that it's a
base class of unity objects and the exact type is clarified by the ids. needs
more research.

=head1 VISUAL TEXT RESTRICTIONS

quest descriptions have space for 4 lines, seem to need newlines as they break
below ui elements otherwise,
fit about this much: "Have 2 ships in your main fleet. Mmmmmmm mmm"

ship greeting texts have space for 4 lines and auto-break,
fit about this much: "mmm mmmmmm mmmmmm mmmmm mmmmmm", 630 px

I have a small script that can calculate the width of a string in a given font.

The font for the bottom pop up menu was too wide, so i replace it during patch
building with one that's more narrow and fits more characters.

=head1 TEXTURES

These are a bit annoying as a dictionary approach won't work well there. Maybe
at least transcribe the texts into a glossary?

In order to avoid degradation by way of DDS compression we use UnityTexTool to
convert the raw unityex *.tex files directly into PNG and back.

=head1 ASSEMBLY-CSHARP.DLL

Contains mostly strings in UCS-2 LE. But however a FEW strings (enums) are also
UTF8. No idea if the latter show up ingame.

There's a bunch of tools to inspect this, and even a bunch that can compile a
dll again, but none of these that i tried were able to recompile the dll into
something that doesn't crash the vita, so i went the way of binary modding the
dll.

As for simply unpacking it, Jetbrains C# Decompiler seems to be the best option
and results in perfectly readable C# code.

Sadly due to the strings being in UTF16 and binary modding not allowing changes
to the byte length, it's necessary to mod the fonts in order to show more
characters per byte than usually possible.

Each string of the dll is shown by every place in the code that uses the same
text, and the code often joins strings with numbers or names, so a translation
that fits one screen can break another. Before changing the translation of a
dll string, run find_dll_string_uses.pl, which lists the places in decompiled
source that use it; its POD says which decompiles to give it.

A-OTF-ShinGoPro-Regular.ttf in assets 2, used for quest name texts, ship greetings, ...
A-OTF-UDShinGoPro-Regular.ttf in assets 3, used for the popup button guide at the bottom, ...
(there's more fonts)

online font tester: http://torinak.com/font/lsfont.html

For modding fonts i use FontForge. When using it there might be an error window
in the taskbar but not actually visible, click on that and hit esc once.

=head1 BUILDING THE PATCH

The following stuff doesn't need to be done everytime, it's just preparation.

- install Perl 5.20 or newer (Strawberry Perl or Cygwin's) and the modules from
  the cpanfile, with a fixed IO::All from GitHub first:
    cpanm https://github.com/wchristian/io-all-pm/archive/refs/tags/v0.87001.tar.gz
    cpanm --installdeps .
  (Imager needs FreeType for Imager::Font::FT2.)
- install FontForge, which the build finds through the FONTFORGE environment
  variable, PATH or its default install folders
- put unityex in ../unity_tools
- put the decrypted game in ../kc_original/repatch/PCSG00684
  - decrypt on console: https://github.com/TheRadziu/NoNpDRM-modding/wiki#obtaining-decrypted-game-assets-from-nonpdrm-rips-through-vitashell-decryption-on-console
  - decrypt on pc: https://github.com/TheRadziu/NoNpDRM-modding/wiki#obtaining-decrypted-game-assets-from-nonpdrm-rips-through-psvpfstools-decryption-on-pc
- OPTIONAL (only necessary if you need or want to inspect the source code), after
  the first build, which creates ../kc_original_unpack:
  open ../kc_original\Media\Managed\Assembly-CSharp.dll in JetBrains dotPeek
  - right-click Assembly-CSharp, export to project (might need two clicks (???))
  - ..\kc_original_unpack\Media\Managed\
  - progress bar in bottom right

- edit any of the following files to add new japanese strings or translations
  - kc.po either with PoEdit or a simple text editor
  - en/Unity_Assets_Files for images
- to add translated images the *.tex files in kc_original_unpack will need to be
  converted to PNG with UnityTexTool. when put in the right directory the patch
  builder will pick them up on its own

- # perl _build_translation_patch.pl
  - "perl _build_translation_patch.pl --help" lists its options, and its POD
    has the details. It runs without asking anything, writes a log per step
    into ../build_logs, and stops at the first step that fails.
  - --vita3k-ux0 installs the result into the Vita3K emulator, and --vita copies
    it onto a Vita, for example --vita E:/rePatch/PCSG00684. Users reported that
    rePatch 3.0 works, while 2.71 froze at the loading screen.
  - --vita3k-ux0 needs --vita3k-patch as well, Vita3K's patch folder (next to
    its fs folder). See "THE VITA3K BUILD" below for what goes there.
  - UnityEX opens a window for each asset file it unpacks or imports. To keep
    those off your desktop, the --remote-* options run these steps on another
    Windows machine over SSH.

This script then will do all of this:

If ../kc_original_unpack doesn't exist yet, it first unpacks the game's asset
files there. This deletes many files in kc_original_unpack that aren't needed
and would slow things down.

It attempts to replace strings in unpacked binary files from the units asset
files.

It attempts to replace strings in Assembly-CSharp.dll with their translations.
It might complain, depending on whether the translation dictionary has changed,
that tuples are missing. Add them judiciously to the font_mod_character_pairs
file until it stops complaining. Tuples can probably be very long. The
translation will be padded if more bytes are necessary. However shorter tuples
might be useful for reusing things. (Then again we have 5000 glyphs available.)

Then it sets up the fonts to prepare them for injecting character tuples:

- Directories are created with copies of the fonts that contain 5000+
  prepared glyphs in the first "Private Use Area".
- Then copies of these directories are made and multi-character strings injected
  into the prepared glyphs according to font_mod_character_pairs.
- After that those mod directories are converted into fonts which are placed in
  the appropriate translation candidate sub-directories.

(The script caches font directories in ../fonts to speed things up. If you
suspect something went wrong, deleting either of them will cause them to be
rebuilt.)

Then it writes report_label_overflow, which lists the translated UI labels whose
text doesn't fit them in the game: text that is cut off, shrunk to a smaller
font than the Japanese text, or makes its label grow past the Japanese text's
size. It measures in the font that the patch gives the game, icons included,
and judges each label by what the game does with its text when it is too long.

Then it injects the fonts and other asset files from the directory
kc_original_unpack_modded into asset files in kc_translation_mod_candidate, and
moves the UI elements that transform_mods.cache lists, by patching their
positions in those asset files.

And lastly, if asked to, it installs the result into Vita3K, or copies it onto a
Vita, where it deletes files in the game's Media folder that the build didn't
produce.

=head2 THE VITA3K BUILD

Vita3K-Plus maps the game folder straight to ux0/app/PCSG00684 and ignores
ux0/patch, so --vita3k-ux0 copies the untouched game from
../kc_original/repatch/PCSG00684 over that folder first, to undo the build
installed before, and then copies the build over it. Vita3K must not be running
meanwhile.

The Vita3K install also gets longer C# strings than the Vita patch. The game's
C# code is compiled ahead of time into eboot.bin, which finds the strings of
Assembly-CSharp.dll by their offset, so on the Vita every translated string has
to fit into the byte length of its Japanese original, with glyphs that hold two
letters each (see font_mod_character_pairs). The Vita patch keeps these squeezed
strings. For Vita3K, grow_dll_strings.pl writes the full translations into the
installed DLL and writes PCSG00684_kc-vita-translation.txt into Vita3K's patch
folder, which points the eboot's entries for those strings at them. This works
for the strings listed in eboot_string_entries.tsv; the others keep their
squeezed versions.

eboot_string_entries.tsv and eboot_unused_strings.tsv come from
find_eboot_string_entries.pl, which reads a decrypted eboot. To get one, tick
"ELF Dumping" in Vita3K's settings (Debug tab) and start the game from the game
list; Vita3K then writes every loaded module to elfdumps/PCSG00684/ in its
folder. The lists only change with a new game version, so this is only needed
once.

To get the untouched game back in Vita3K, copy ../kc_original/repatch/PCSG00684
over ux0/app/PCSG00684 again, and delete PCSG00684_kc-vita-translation.txt from
the patch folder.

=head1 BUILDING A PATCH UPDATER

Since the patch itself will be pretty big, it's nice for working with others to
have a small patcher to apply incremental changes without downloading the whole
thing.

To do this i chose Download Inno Setup XDELTA Patch Maker 2.5.6.7, which is only
available from Softpedia because the russian author has no own site, but seems
to work fairly ok.

https://www.softpedia.com/get/Programming/Patchers/Inno-Setup-XDELTA-Patch-Maker.shtml

Preparation: Have a previously known version of the translation patch unpacked
in a directory; and have a release candidate built with a version number
assigned.

- run ISXPM
- click "load project" in the bottom right, and load
  ISXPM.Patcher.KancolleKai/ISXPM.Patcher.KancolleKai.ini
- (note that if you save now, it'll go into the projects dir of ISXPM. to get
  config changes into the repo the ini needs to be copied manually)
- paste the path to the previous version in the "old version" field
- paste the path to the release candidate in the "final version" field
- update the "patch name" field to indicate from which ver to which ver it goes
- adjust the "patch output" field to set where the exe is saved
- click "build patch"
