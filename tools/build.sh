#!/bin/zsh
# Rebuilds everything from data/: geometry, Blender export (tiles shared between 6 processes), Godot import.
# Usage: tools/build.sh [path of the Godot binary]
# A side road (tools/workshop/download/corridor.py), once the route is built: BRANCH=galibier tools/build.sh
# To publish the result, cut it into packs afterwards: uv run workshop packs OUT --release NAME (docs/releasing.md)
set -e
cd "${0:A:h}/.."
ASSETS=godot/assets${BRANCH:+/branches/$BRANCH}
mkdir -p $ASSETS/tiles
BLENDER=${BLENDER:-/Applications/Blender.app/Contents/MacOS/Blender}
GODOT=${1:-${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}}
LOGS=$(mktemp -d)
PROCESSES=6

steps() { for step in "$@"; do uv run -q workshop $step; done }

# blender SCRIPT [arguments]: silent; if it fails, shows the end of what it said.
blender() {
    local log="$LOGS/${(j:-:)@}.log"
    $BLENDER -b --factory-startup --python-exit-code 1 --python tools/workshop/blender/$1.py -- "${@:2}" > "$log" 2>&1 && return
    echo "Blender failed: $*"
    tail -20 "$log"
    return 1
}

# render FILE KIND WHICH: only if the image is missing (delete data/renders to make them all again).
render() { [ -e "data/renders/$1.npz" ] || blender renders $2 $3; }

# Everything that a side road shares with the route.
all_but_roads() {
# Images of trees, grass and facades computed by Cycles.
for k in {0..7}; do render tree_$k tree $k; done
for k in {0..7}; do render grasses_$k grasses $k; done
for k in {0..3}; do render bush_$k bush $k; done
# Winter: bare broadleaves and larches, bare bushes, snow on the firs and pines. They take the size of the previous ones.
for k in {0..4}; do render bare_$k bare $k; render snowy_tree_$k snow $k; done
for k in {0..3}; do render bare_bush_$k bare_bush $k; done
# Trees of the gardens, in summer and in winter, and flowers.
for k in {0..7}; do render garden_tree_$k garden_tree $k; done
for k in {0..9}; do render flower_$k flower $k; done
for style in house chalet old modern; do render facade_$style facade $style; done

# Passers-by: shapes and motions, out of the files of their author.
JOBS=()
for k in {0..$((PROCESSES - 1))}; do blender people $k $PROCESSES & JOBS+=($!); done
for job in $JOBS; do wait $job; done

steps textures garage sounds radio sky street-lamps walkways people rescuer host child ski-lifts ski-runs seasons gardens snowbanks driving-lines buses
blender cockpits
}

if [ -n "$BRANCH" ]; then
    steps download geometry textures snowbanks driving-lines gardens
else
    steps assets download geometry
    all_but_roads
fi

JOBS=()
for k in {0..$((PROCESSES - 1))}; do blender export tiles $k $PROCESSES & JOBS+=($!); done
blender export scenery & JOBS+=($!)
[ -n "$BRANCH" ] || { blender export scene & JOBS+=($!); }
for job in $JOBS; do wait $job; done

"$GODOT" --headless --path godot --import > "$LOGS/import.log" 2>&1 || { tail -20 "$LOGS/import.log"; exit 1; }
echo "Done. $(ls $ASSETS/tiles/*.gltf | wc -l | tr -d ' ') tiles."
