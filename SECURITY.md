# Security

## Reporting a problem

Please do not open a public issue for a security problem. Use the
[private report form](https://github.com/sboily/project-valley/security/advisories/new) ("Security" tab, "Report a vulnerability"):
only the maintainer reads it. Say what you did, what happened, and with which version and system. This is a project made in spare time:
expect an answer within two weeks or so. You will be named in the changelog if you wish.

Only the latest version is supported.

## What the game does on your computer

- **Network.** At start, the game reads one file of this repository, `packs/3.json`: the list of the scenery packs and the number of the latest
  version. It downloads the packs that you choose from the address in that list. When a newer version of the game is out, it offers to open
  its download page in your browser, and never installs anything by itself. While you have chosen "Real weather", and only then, it asks
  api.open-meteo.com for the weather of nine places along the road every ten minutes; the question is the same for everyone. It sends nothing else: no
  account, no statistics, no identifier. A copy of the project where the scenery was built with `tools/build.sh` only uses the network for that weather.
- **Files.** Settings, results, packs, the pictures of the journey and the last weather read go into the game's own folder ("user data" of Godot; on Windows,
  `%APPDATA%\Project Valley`). Nothing is written elsewhere.
- **Windows.** The program is not signed yet, which is why Windows warns about it. Only take it from the releases of this repository.
- **Steering wheel (Mac).** The small program `wheel_mac` talks to the Logitech G923 by USB, only while the game runs. macOS may ask for
  the "Input Monitoring" permission: refusing it only disables the wheel. The program opens that wheel alone and reads no keyboard.

## How the packs are protected

A pack should only hold pictures, meshes and sounds, but the format of Godot also allows code. This is why:

- only `https` addresses are accepted, for the list, the packs and any redirection;
- the list gives the size and the SHA-256 fingerprint of each file, and a file that does not match is deleted without being opened;
- before a pack is opened, its table of contents is read: one that holds anything outside the folders of the scenery is refused;
- even then, when a pack holds a file with the same path as a file of the program, the program's own file is used.

A scene of the scenery could still carry code of its own. The trust therefore rests on the list, that is, on this repository. Do not point
the game (`PACKS_ADDRESS`) at a list from a source that you do not trust.

The tools in `tools/` download from public servers and run on the computer of whoever builds the scenery; they are not needed to play.
