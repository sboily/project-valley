# Publishing a version

The program and the scenery live their own lives, each with its own releases of this repository:

| Release | Content | When | What players see |
| --- | --- | --- | --- |
| `v0.1.0`, `v0.1.1`… | the program: a disk image for the Mac, about 30 MB | the game changes | "New version available" on the home screen, which opens the download page |
| `scenery-1`, `scenery-2`… | the packs that changed, 340 to 960 MB each | the scenery changes | "Scenery: update" on the home screen; the game downloads and installs it |

Both notices come from one file of this repository, `packs/2.json`, which the game reads at every start: the latest version of the program, and
the list of the packs, each with the release where its file is. Nothing changes for the players until that file is pushed, so it always comes
**last**: it must never name something that is not there yet. How packs work is in [technical.md](technical.md#downloadable-scenery).

The game reads all this without an account: the repository has to be public.

**Never delete a scenery release**: the packs that have not changed since stay there, and older games still need the others.

## The scenery

With the number after that of the last scenery release:

```sh
uv run workshop packs dist/packs --release scenery-2     # says which files go into the release
gh release create scenery-2 dist/packs/FILE.pvp… --latest=false --title "Scenery 2" --notes "What changes. Downloaded by the game: nothing to install by hand."
cp dist/packs/manifest.json packs/2.json                 # then commit and push
```

`--latest=false` keeps the "Latest" label, and the link of the README, on the program.

## The program, for the Mac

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
git push                        # the release takes the commit that GitHub knows
gh release create v0.2.0 dist/Project-Valley-0.2.0.dmg --latest --title "Project Valley 0.2.0" --notes-file NOTES.md
tools/release/announce.sh       # writes the version into the lists: then commit and push packs/
```

The script exports the last commit, never the working folder. It adds the steering wheel program, signs everything, sends the game then
the disk image to Apple (usually a few minutes each) and attaches the answers. `--trial` skips Apple: that image only opens on the Mac that made it.

## Trying it before publishing

```sh
tools/release/try.sh dist/Project-Valley-0.2.0.dmg dist/packs
```

The game starts as on a new computer, without scenery, and downloads the packs from this one. Nothing goes through the Internet. Your settings
and race results are those of your usual game.

## When older games can no longer read the scenery

Increase `FORMAT` in `packs.gd` and in `tools/workshop/packs/build.py`: the new games read `packs/3.json`, the older ones keep `packs/2.json` and
the scenery it names. `announce.sh` also writes the new version of the program into it, so that their players know. `packs/1.json` only
serves version 0.1.0, which does not know how to announce anything.
