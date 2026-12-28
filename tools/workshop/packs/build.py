"""Step "packs": cuts the scenery into packs that the game downloads (godot/src/packs/), and writes their list.

    uv run workshop packs OUT --release scenery-2 [--only core,map,km-000-019]

OUT receives one .pvp file per pack and manifest.json. A pack that has not changed since the list published in packs/
stays in the release where it already is: only the others are to be put in the new one.

    core         cars, sounds, sky, materials: changes rarely
    map          the route, the distant mountains, everything that covers the whole region
    km-xxx-yyy   the tiles around these kilometres of the route

Only what Godot has imported goes in: run Godot once with --import before.
"""

import argparse
import json
import os
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from workshop.packs.content import all_packs
from workshop.packs.writing import PackError, write_pack
from workshop.paths import ROOT

FORMAT = 2  # as in godot/src/packs/packs.gd: a game reads only the packs of its own format
PUBLISHED = ROOT / "packs" / f"{FORMAT}.json"  # the list that the games read
RELEASES = "https://github.com/sboily/project-valley/releases/download"
AT_ONCE = 4  # packs written at the same time


def _options():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("out", type=Path)
    parser.add_argument("--release", required=True, help="the release that will hold the packs that have changed")
    parser.add_argument(
        "--only", help="keys of the packs to make, separated by commas; the manifest then lists only those"
    )
    parser.add_argument("--godot", default=os.environ.get("GODOT", "/Applications/Godot.app/Contents/MacOS/Godot"))
    return parser.parse_args()


def _with_release(entry, published, new_release):
    """The same entry, with the release where its file is, or will be."""
    before = next((pack for pack in published.get("packs", []) if pack["file"] == entry["file"]), None)
    return entry | {"release": before["release"] if before else new_release}


def main():
    options = _options()
    out = options.out.resolve()
    out.mkdir(parents=True, exist_ok=True)
    packs = [pack for pack in all_packs() if not options.only or pack.key in options.only.split(",")]
    try:
        with ThreadPoolExecutor(AT_ONCE) as pool:
            entries = list(pool.map(lambda pack: write_pack(pack, out, options.godot), packs))
    except PackError as error:
        sys.exit(str(error))
    published = json.loads(PUBLISHED.read_text()) if PUBLISHED.exists() else {}
    entries = [_with_release(entry, published, options.release) for entry in entries]
    manifest = {"format": FORMAT, "program": published.get("program", ""), "base": RELEASES, "packs": entries}
    (out / "manifest.json").write_text(json.dumps(manifest, indent=1, ensure_ascii=False) + "\n")
    changed = [entry["file"] for entry in entries if entry["release"] == options.release]
    print(f"To put in the release {options.release}: {' '.join(changed) or 'nothing, no pack has changed'}")
    download, disk = (sum(entry[size] for entry in entries) / 1e9 for size in ("size", "unpacked"))
    print(f"{download:.2f} GB to download, {disk:.2f} GB on the disk")
