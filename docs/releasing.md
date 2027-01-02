# Publishing a version

The program and the scenery live their own lives, each with its own releases of this repository:

| Release | Content | When | What players see |
| --- | --- | --- | --- |
| `v0.1.0`, `v0.1.1`… | the program: a disk image for the Mac, about 40 MB, and an archive for Windows, about 50 MB | the game changes | "New version available" on the home screen, which opens the download page |
| `scenery-1`, `scenery-2`… | what changed in each pack: from a few kilobytes to 1 GB | the scenery changes | "Scenery: update" on the home screen; the game downloads and installs it |

Both notices come from one file of this repository, `packs/5.json`, which the game reads at every start: the latest version of the program, and
the list of the packs, with the release where each of their files is. Nothing changes for the players until that file is pushed, so it always comes
**last**: it must never name something that is not there yet. How packs work is in [technical.md](technical.md#downloadable-scenery).

The game reads all this without an account: the repository has to be public.

**Never delete a scenery release**: a pack is made of the files of several releases, and older games still need the others.

## The scenery

With the number after that of the last scenery release:

```sh
uv run workshop packs dist/packs --release scenery-3     # says which files go into the release
gh release create scenery-3 dist/packs/FILE.pvp… dist/packs/contents.json.gz --latest=false --title "Scenery 3" --notes "What changes. Downloaded by the game: nothing to install by hand."
cp dist/packs/manifest.json packs/5.json                 # then commit and push
```

The command compares the scenery with `contents.json.gz` of the previous release, which holds the fingerprint of every file: **never forget to
publish the new one**. Godot does not import a model the same way twice: a tile that is imported again counts as changed, even if nothing in it
has moved. Work from the copy of the project that made the previous release, or players download more than needed. The geometry step helps: it keeps
the triangles of the terrain that it finds in `data/meshes`, so that a tile where the ground has not changed comes out the same
(`geometry/steady_triangles.py`).

A side road is a pack like the others: once built (`BRANCH=galibier tools/build.sh`), the command finds it in `godot/assets/branches/` and names the
stretches it needs. Where that folder is missing, the side road would vanish from the list: look at `manifest.json` before publishing it.

`--latest=false` keeps the "Latest" label, and the link of the README, on the program.

## The program

Both versions are made on a Mac, from the same commit, and go out together in the same release: the game tells every player of a new version, whatever
their system. What the two scripts share is in `tools/release/common.sh`.

Once per computer:

1. In Godot, *Editor > Manage Export Templates*, download those of version 4.8.
2. Have a "Developer ID Application" certificate in the keychain (Apple Developer Program), and Xcode.
3. On [account.apple.com](https://account.apple.com), create an app-specific password, then store it in the keychain:

   ```sh
   xcrun notarytool store-credentials project-valley --apple-id YOUR_ADDRESS --team-id YOUR_TEAM
   ```

For each version, 0.2.0 for example: set `config/version` in `godot/project.godot`, date the version in `CHANGELOG.md`, commit, then

```sh
tools/release/mac.sh            # dist/Project-Valley-VERSION.dmg, signed and notarized
tools/release/windows.sh        # dist/Project-Valley-VERSION-windows.zip
git push                        # the release takes the commit that GitHub knows
gh release create v0.2.0 dist/Project-Valley-0.2.0.dmg dist/Project-Valley-0.2.0-windows.zip --latest --title "Project Valley 0.2.0" --notes-file NOTES.md
tools/release/announce.sh       # writes the version into the lists: then commit and push packs/
```

The scripts export the last commit, never the working folder. The one for the Mac adds the steering wheel program, signs everything, sends the game then
the disk image to Apple (usually a few minutes each) and attaches the answers. `--trial` skips Apple: that image only opens on the Mac that made it.

**Windows.** The archive holds a single program, with everything inside, and the licences. It is not signed: Windows warns the player the first time, and
the README says what to do. A certificate would remove that warning; the preset `Windows` of `godot/export_presets.cfg` has the options for it (`codesign/`).

## Trying it before publishing

```sh
tools/release/try.sh dist/Project-Valley-0.2.0.dmg dist/packs
```

The game starts as on a new computer, without scenery, and downloads the packs from this one: `dist/packs` must hold the files of all the
releases that `manifest.json` names. Nothing goes through the Internet. Your settings
and race results are those of your usual game.

## When older games can no longer read the scenery

Copy `packs/5.json` to `packs/6.json`, and increase `FORMAT` there, in `packs.gd` and in `tools/workshop/packs/build.py`: the new games read that
list, the older ones keep `packs/5.json` and the scenery it names. `announce.sh` also writes the new version of the
program into the older lists, so that their players know.

`packs/4.json` serves versions 0.2.0 and 0.3.0, which only know five models of parked cars; `packs/3.json` serves version 0.1.3, which does not
know the materials of Briançon; `packs/2.json` serves versions 0.1.1 and 0.1.2, where a pack was a single file; `packs/1.json` serves version
0.1.0, which does not know how to announce anything. All four stay at the scenery that they can read: these players get the next ones with the
new game.
