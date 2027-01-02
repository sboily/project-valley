# What the scripts that make the program for each system share: read with "source", after root=.
# GODOT replaces the program that is found here.
godot=${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}
templates="$HOME/Library/Application Support/Godot/export_templates/4.8.stable"
version=$(sed -n 's/^config\/version="\(.*\)"/\1/p' "$root/godot/project.godot")

fail() { echo "$1" >&2; exit 1 }

check_tools() {  # TEMPLATE
    [[ -x $godot ]] || fail "Godot not found: give its path in GODOT."
    [[ -e $1 ]] || fail "Export templates not found: in Godot, Editor > Manage Export Templates."
    [[ -z $(git -C "$root" status --porcelain) ]] || echo "Warning: what is not committed will not be in the game."
}

# A copy of the commit, never the working folder: neither the scenery nor any stray file can slip in.
copy_commit() {  # FOLDER
    mkdir -p "$1"
    git -C "$root" archive HEAD | tar -x -C "$1"
}

# Exports the game of this copy with one of the presets of godot/export_presets.cfg.
export_game() {  # FOLDER PRESET TEMPLATE RESULT
    local presets="$1/godot/export_presets.cfg" log="$1/export.log" kind
    # The options of a preset are in a section of their own, which only carries its number.
    local number=$(awk -v name="name=\"$2\"" '/^\[preset\.[0-9]+\]$/ { gsub(/[^0-9]/, ""); n = $0 } $0 == name { print n }' "$presets")
    [[ -n $number ]] || fail "No preset named $2."
    for kind in release debug; do  # Godot wants both, and uses the first
        sed -i '' "s|^\[preset\.$number\.options\]\$|&\\"$'\n'"custom_template/$kind=\"$3\"|" "$presets"
    done
    echo "Exporting version $version…"
    run_godot "$1/godot" "$log" --import
    run_godot "$1/godot" "$log" --export-release "$2" "$4"
    [[ -e $4 ]] || { cat "$log" >&2; fail "Godot exported nothing." }
}

run_godot() {  # PROJECT LOG ARGUMENTS…
    "$godot" --headless --path "$1" "${@:3}" > "$2" 2>&1 || { cat "$2" >&2; fail "Godot failed." }
}
