"""Step "packs": cuts the scenery into packs that the game downloads (godot/src/packs/), and writes their list.

    uv run workshop packs OUT --release scenery-2 [--only core,map,km-000-019]

OUT receives manifest.json, contents.json.gz and one .pvp file per pack that has changed since the list published in
packs/: only what changed, or the whole pack when that has become too much (updates.py).

    core         cars, sounds, sky, materials: changes rarely
    map          the route, the distant mountains, everything that covers the whole region
    km-xxx-yyy   the tiles around these kilometres of the route
    galibier     a side road, among the "branches": extras that need a stretch of the route
    music        the stations of the car radio: an "extra", which the route does without

Only what Godot has imported goes in: run Godot once with --import before.
"""

import argparse
import json
import os
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from workshop.packs.content import all_packs
from workshop.packs.updates import CONTENTS, held_by, lines_of, parts_of, published_contents, version_of, write_contents
from workshop.packs.writing import PackError, read_content
from workshop.paths import ROOT

FORMAT = 5  # as in godot/src/packs/packs.gd: a game reads only the packs of its own format
PUBLISHED = ROOT / "packs" / f"{FORMAT}.json"  # the list that the games read
RELEASES = "https://github.com/sboily/project-valley/releases/download"
AT_ONCE = 4  # packs read or written at the same time


def _options():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("out", type=Path)
    parser.add_argument("--release", required=True, help="the release that will hold the packs that have changed")
    parser.add_argument(
        "--only", help="keys of the packs to make, separated by commas; the manifest then lists only those"
    )
    parser.add_argument("--godot", default=os.environ.get("GODOT", "/Applications/Godot.app/Contents/MacOS/Godot"))
    return parser.parse_args()


def _write_what_changed(packs, published, options):
    """Lines of the packs in the new list."""
    lines, before = {pack["key"]: pack for pack in lines_of(published)}, published_contents(published, RELEASES)
    out = options.out.resolve()

    def parts(pack):
        key = pack.key
        return parts_of(key, contents, lines.get(key), before.get(key), options.release, (out, options.godot))

    with ThreadPoolExecutor(AT_ONCE) as pool:
        read = pool.map(lambda pack: read_content(pack, out / "work" / pack.key), packs)
        contents = dict(zip([pack.key for pack in packs], read, strict=True))
        parts_of_packs = list(pool.map(parts, packs))
    held = {
        pack.key: held_by(pack.key, contents, before.get(pack.key, {}), made)
        for pack, made in zip(packs, parts_of_packs, strict=True)
    }
    write_contents(held, out / CONTENTS)
    return [
        {
            "key": pack.key,
            "title": pack.title,
            **pack.description,
            "version": version_of(made, lines.get(pack.key)),
            "parts": made,
        }
        for pack, made in zip(packs, parts_of_packs, strict=True)
    ]


def main():
    options = _options()
    options.out.mkdir(parents=True, exist_ok=True)
    packs = [pack for pack in all_packs() if not options.only or pack.key in options.only.split(",")]
    published = json.loads(PUBLISHED.read_text()) if PUBLISHED.exists() else {}
    try:
        lines = _write_what_changed(packs, published, options)
    except PackError as error:
        sys.exit(str(error))
    extras, branches = ({pack.key for pack in packs if getattr(pack, kind)} for kind in ("extra", "branch"))
    manifest = {
        "format": FORMAT,
        "program": published.get("program", ""),
        "base": RELEASES,
        "packs": [line for line in lines if line["key"] not in extras | branches],
        "branches": [line for line in lines if line["key"] in branches],
        "extras": [line for line in lines if line["key"] in extras],
    }
    (options.out / "manifest.json").write_text(json.dumps(manifest, indent=1, ensure_ascii=False) + "\n")
    every_part = [part for line in lines for part in line["parts"]]
    new = [part["file"] for part in every_part if part["release"] == options.release]
    to_publish = " ".join([*new, CONTENTS]) if new else "nothing, no pack has changed"
    print(f"To put in the release {options.release}: {to_publish}")
    download, disk = (sum(part[size] for part in every_part) / 1e9 for size in ("size", "unpacked"))
    print(f"{download:.2f} GB to download, {disk:.2f} GB on the disk")
