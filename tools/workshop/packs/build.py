"""Step "packs": cuts the scenery into packs that the game downloads (godot/src/packs/), and writes their list.

    uv run workshop packs OUT [--base URL] [--only core,map,km-000-019]

OUT receives one .pvp file per pack and manifest.json.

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

FORMAT = 1  # as in godot/src/packs/packs.gd: a game reads only the packs of its own format
AT_ONCE = 4  # packs written at the same time


def _options():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("out", type=Path)
    parser.add_argument(
        "--base", default="", help="address of the folder that will hold the packs; empty: next to the manifest"
    )
    parser.add_argument(
        "--only", help="keys of the packs to make, separated by commas; the manifest then lists only those"
    )
    parser.add_argument("--godot", default=os.environ.get("GODOT", "/Applications/Godot.app/Contents/MacOS/Godot"))
    return parser.parse_args()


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
    manifest = {"format": FORMAT, "base": options.base, "packs": entries}
    (out / "manifest.json").write_text(json.dumps(manifest, indent=1, ensure_ascii=False) + "\n")
    download, disk = (sum(entry[size] for entry in entries) / 1e9 for size in ("size", "unpacked"))
    print(f"{download:.2f} GB to download, {disk:.2f} GB on the disk")
