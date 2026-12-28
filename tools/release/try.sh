#!/bin/zsh
# Tries the game as someone who has just installed it: no scenery at first, and packs downloaded from this computer.
#
#   tools/release/try.sh dist/Project-Valley-0.1.0.dmg dist/packs [--keep]
#
# With --keep, what was downloaded stays for the next trial: the game then starts with its scenery.
set -eu
image=${1:?disk image missing}
packs=${2:?folder of the packs missing}
packs=${packs:A}
trial=${${TMPDIR:-/tmp}%/}/project-valley-trial
port=8791
[[ ${3:-} == --keep ]] || rm -rf "$trial"
mkdir -p "$trial/web" "$trial/scenery" "$trial/image"

# The same installation as by hand: the game leaves its disk image.
hdiutil attach -quiet -nobrowse -readonly -mountpoint "$trial/image" "$image"
ditto "$trial/image/Project Valley.app" "$trial/Project Valley.app"
hdiutil detach -quiet "$trial/image"

mkdir -p "$trial/web/packs"
for release in $(sed -n 's/.*"release": "\(.*\)".*/\1/p' "$packs/manifest.json" | sort -u); do
    ln -sfn "$packs" "$trial/web/packs/$release"  # one folder holds them all here
done
sed "s|\"base\": \".*\"|\"base\": \"http://127.0.0.1:$port/packs\"|" "$packs/manifest.json" > "$trial/web/manifest.json"
python3 -m http.server $port --bind 127.0.0.1 --directory "$trial/web" > "$trial/server.log" 2>&1 &
server=$!
trap 'kill $server' EXIT
sleep 1
echo "Scenery of this trial: $trial/scenery (delete $trial afterwards)"
PACKS="$trial/scenery" PACKS_ADDRESS="http://127.0.0.1:$port/manifest.json" "$trial/Project Valley.app/Contents/MacOS/Project Valley"
