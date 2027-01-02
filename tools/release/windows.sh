#!/bin/zsh
# Makes the archive that holds the game for Windows: dist/Project-Valley-VERSION-windows.zip, from the last commit.
# Runs on a Mac: Godot can export for the other systems. The game is a single file, which also starts from inside the
# archive; it is not signed, so Windows asks for a confirmation the first time (docs/releasing.md).
#
#   tools/release/windows.sh
#
# Needs Godot 4.8 and its export templates. GODOT and TEMPLATE (windows_release_x86_64.exe) replace what the script finds
# by itself.
set -eu
root=${0:A:h:h:h}
source "$root/tools/release/common.sh"
template=${TEMPLATE:-$templates/windows_release_x86_64.exe}
check_tools "$template"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
name="Project-Valley-$version-windows"
folder="$work/archive/Project Valley"
mkdir -p "$folder" "$root/dist"
copy_commit "$work/source"
export_game "$work/source" Windows "$template" "$folder/Project Valley.exe"
for text in LICENSE CREDITS.md; do  # several licences ask for them; a text that Notepad opens
    sed 's/$/'$'\r''/' "$work/source/$text" > "$folder/${text%.md}.txt"
done

rm -f "$root/dist/$name.zip"
(cd "$work/archive" && zip -q -r -X "$root/dist/$name.zip" "Project Valley")
echo "$root/dist/$name.zip: $(( $(stat -f %z "$root/dist/$name.zip") / 1000000 )) MB, sha256 $(shasum -a 256 "$root/dist/$name.zip" | cut -d' ' -f1)"
