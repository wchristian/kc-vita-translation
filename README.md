![Preview Image](https://repository-images.githubusercontent.com/159063020/4063d800-ad68-11e9-8e84-8ce737590e00)

Kantai Collection Vita Translation Kai
======================================

This is a work in progress project to produce a Kantai Collection Vita
multilingual translation.

Participants of this project are required to abide by the
[CODE OF CONDUCT](CODE_OF_CONDUCT.md).

Installing The Translation
--------------------------

### Prerequisites
This assumes you have:
* a PS Vita
* VitaShell installed
* rePatch installed
* KanColle Kai v1.00 with patch v1.02 installed
* about 3gb free on the Vita
* a downloaded patcher executable from our [releases section](https://github.com/wchristian/kc-vita-translation/releases)

### Preparation
If you have the prerequisites, follow these steps to prepare:
* on your PC, create a path somewhere like this: `d:\kancolle_kai_original\repatch\PCSG00684\`
* in Vitashell, navigate to `ux0:data/`, triangle > new > new folder, name it kcv
* in Vitashell, navigate to `ux0:app/`, put the selector on `PCSG00684`, triangle > open decrypted
* move down the list, mark each entry with square, then triangle > copy
* navigate to `ux0:data/kcv/`, triangle > paste, that'll take a while
* in Vitashell, navigate to `ux0:patch/`, put the selector on `PCSG00684`, triangle > open decrypted
* move down the list, mark each entry with square, then triangle > copy
* navigate to `ux0:data/kcv/`, triangle > paste, that'll take a while
* hit select to connect the vita to your pc and copy the content of `ux0:data/kcv/` into `d:\kancolle_kai_original\repatch\PCSG00684\`
* this folder will act as a backup in the future, keep it as is. maybe zip if it you're tight on space
* delete `ux0:data/kcv/`

### Installation
With preparations done, time to create the actual translation patch
* create a copy of the folder `d:\kancolle_kai_original\` as `d:\kancolle_kai_translation\`
* run the patcher executable, and select `d:\kancolle_kai_translation\` as the folder for it to work in and click start
* once done, copy the repatch folder inside `d:\kancolle_kai_translation\` to `ux0:` on your vita, repatch must be in the root of the ux0: drive

Now you can run the game with the translation patch.

Contributing Translations
-------------------------

Edit any of the following files to add new japanese strings or translations:
  - kc.po either with PoEdit or a simple text editor
  - en/Unity_Assets_Files for images

Then create issues with links and explanation of your edited files.

If you want to make it a little nicer for us, make a fork of the repo and create pull requests.

### Translations Made By AI

Since 2026-12, some translations in kc.po have been written or changed by Claude, an AI.
Each of them has translator comments that say so: a dated line for every change, and a
marker that says what the change replaced.

```
# Claude 2026-12-16: reworded to say what can't be done; the game shows it only when Fleet
#   Expedition is chosen for fleet 1 (DeckModel.IsValidMission)
#   AI-REPLACED-HUMAN, was "It can not be performed in the first fleet"
# Claude 2026-12-16: seen in Vita3K, strategy map, Fleet Expedition chosen for fleet 1
msgctxt "Assembly-CSharp.dll|4500712"
msgid "第一艦隊では実行できません"
msgstr "No expeditions for the First Fleet"
```

- `AI-REPLACED-HUMAN, was "..."`: Claude replaced a human's translation, which is quoted as
  it was.
- `AI-ADDED, was untranslated`: Claude translated an entry that had no translation.
- `AI-REPLACED-AI, was "..."`: Claude changed its own earlier translation.

Search for `AI-REPLACED-HUMAN` to find the human translations Claude overrode. Entries
without a `# Claude` line are human work.

A `seen in Vita3K` or `seen on a Vita` line records that the text was checked in the game.
When you edit or review one of these entries, add a line of your own below the others and
leave theirs as they are, for example `# YourName 2026-12-18: reviewed`.
`perl list_unchecked_translations.pl` lists Claude's translations that nobody has seen in the
game or that no human has reviewed yet.

Further information is here: [README_mith.txt](README_mith.txt), and [the wiki](../../wiki) for some supplementary information.

Building The Patch
------------------

See [README_mith.txt](README_mith.txt).
