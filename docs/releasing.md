# Publishing a version

The program and the scenery are published separately, both as releases of this repository:

| Release | Content | When |
| --- | --- | --- |
| `v0.1.0`, `v0.2.0`… | the program: a disk image for the Mac, about 30 MB | at every version |
| `scenery-1` | the packs: 4.6 GB in seven files | when the scenery changes |

`packs/1.json`, in the repository, is the list of the packs: the game reads it at every start. How packs work is in
[technical.md](technical.md#downloadable-scenery).

The game reads that list and the packs without an account: **the repository has to be public** for the download to work.

## The scenery

```sh
uv run workshop packs dist/packs --base https://github.com/sboily/project-valley/releases/download/scenery-1
gh release create scenery-1 dist/packs/*.pvp --latest=false --title "Scenery" --notes "Downloaded by the game: nothing to install by hand."
mkdir -p packs && cp dist/packs/manifest.json packs/1.json   # then commit and push
```

Always in this order: the list must never name a file that is not there yet. To update the scenery, make the packs again, add the new files
with `gh release upload scenery-1`, then replace the list. Leave the old files in place for a few weeks: some players are still reading the old list.

## The program, for the Mac

Once per computer:

1. In Godot, *Editor > Manage Export Templates*, download those of version 4.8.
2. Have a "Developer ID Application" certificate in the keychain (Apple Developer Program), and Xcode.
3. On [account.apple.com](https://account.apple.com), create an app-specific password, then store it in the keychain:

   ```sh
   xcrun notarytool store-credentials project-valley --apple-id YOUR_ADDRESS --team-id YOUR_TEAM
   ```

For each version: set `config/version` in `godot/project.godot`, date the version in `CHANGELOG.md`, commit, then

```sh
tools/release/mac.sh            # dist/Project-Valley-VERSION.dmg, signed and notarized
gh release create v0.1.0 dist/Project-Valley-0.1.0.dmg --title "Project Valley 0.1.0" --notes-file NOTES.md
```

The script exports the last commit, never the working folder. It adds the steering wheel program, signs everything, sends the game then
the disk image to Apple (usually a few minutes each) and attaches the answers. `--trial` skips Apple: that image only opens on the Mac that made it.

## Trying it before publishing

```sh
tools/release/try.sh dist/Project-Valley-0.1.0.dmg dist/packs
```

The game starts as on a new computer, without scenery, and downloads the packs from this one. Nothing goes through the Internet. Your settings
and race results are those of your usual game.
