"""Fingerprints of everything the workshop writes, to prove that a change of the code did not change the game.

    uv run tools/fingerprints.py save before.json
    … change the code, run the steps again …
    uv run tools/fingerprints.py compare before.json

The arrays of a .npz file are read one by one: the file itself also holds the time it was written.
"""

import argparse
import concurrent.futures as cf
import hashlib
import json
import sys
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent.parent
FOLDERS = ["data/meshes", "godot/assets"]
IGNORED = {".import", ".uid"}


def fingerprint(path):
    h = hashlib.sha256()
    if path.suffix == ".npz":
        with np.load(path) as arrays:
            for name in sorted(arrays.files):
                a = arrays[name]
                h.update(f"{name} {a.dtype} {a.shape}".encode())
                h.update(np.ascontiguousarray(a).tobytes())
    else:
        h.update(path.read_bytes())
    return h.hexdigest()[:16]


def collect(folders):
    files = [p for f in folders for p in sorted((ROOT / f).rglob("*")) if p.is_file() and p.suffix not in IGNORED]
    with cf.ThreadPoolExecutor(8) as pool:
        return dict(zip([str(p.relative_to(ROOT)) for p in files], pool.map(fingerprint, files), strict=True))


def compare(before, after):
    """Prints what differs, folder by folder, and returns the number of differences."""
    changes = {}
    for name in sorted(before.keys() | after.keys()):
        if before.get(name) != after.get(name):
            what = "missing" if name not in after else "new" if name not in before else "changed"
            changes.setdefault((str(Path(name).parent), what), []).append(Path(name).name)
    for (folder, what), names in changes.items():
        print(f"{folder}: {len(names)} {what}, e.g. {', '.join(names[:4])}")
    return sum(map(len, changes.values()))


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("action", choices=["save", "compare"])
    parser.add_argument("file", type=Path)
    parser.add_argument("--folders", nargs="+", default=FOLDERS, help="folders to look at, from the root")
    options = parser.parse_args()
    now = collect(options.folders)
    if options.action == "save":
        options.file.write_text(json.dumps(now, indent=0))
        print(f"{len(now)} files noted")
        return
    before = json.loads(options.file.read_text())
    before = {k: v for k, v in before.items() if any(k.startswith(f + "/") for f in options.folders)}
    differences = compare(before, now)
    print(f"{len(now)} files, {differences} differences")
    sys.exit(differences > 0)


if __name__ == "__main__":
    main()
