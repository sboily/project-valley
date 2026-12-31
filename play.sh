#!/bin/sh
# Starts the game with Godot 4.8. Arguments go to Godot (for example: ./play.sh --fullscreen).
# Godot is looked for in $GODOT, then in /Applications (Mac), then in the PATH.
set -eu
cd "$(dirname "$0")/godot"
for engine in "${GODOT:-}" /Applications/Godot.app/Contents/MacOS/Godot godot4 godot; do
    [ -n "$engine" ] && command -v "$engine" >/dev/null 2>&1 && break
    engine=
done
if [ -z "$engine" ]; then
    echo "Godot 4.8 not found. Install it from godotengine.org, or give its path: GODOT=/path/to/godot ./play.sh" >&2
    exit 1
fi
# First start, or files changed since the last one (git pull): Godot has to prepare them.
if [ ! -e .godot/prepared ] || [ -n "$(find project.godot src shaders locale fonts images assets/tiles assets/scenery -type f -newer .godot/prepared 2>/dev/null | head -1)" ]; then
    echo "Preparing the game files. The first time, this can take a while…"
    log=$("$engine" --headless --path "$PWD" --import 2>&1) || { echo "$log" >&2; exit 1; }
    touch .godot/prepared
fi
exec "$engine" --path "$PWD" "$@"
