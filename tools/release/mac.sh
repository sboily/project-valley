#!/bin/zsh
# Makes the disk image that installs the game on a Mac: dist/Project-Valley-VERSION.dmg, from the last commit.
#
#   tools/release/mac.sh            signed, and notarized by Apple
#   tools/release/mac.sh --trial    signed only: other Macs refuse to open it
#
# Needs Godot 4.8 and its export templates, Apple's developer tools, a "Developer ID Application" certificate in the
# keychain, and the notarization profile that docs/releasing.md explains how to create.
# GODOT, TEMPLATE (macos.zip of the export templates), IDENTITY and PROFILE replace what the script finds by itself.
set -eu
root=${0:A:h:h:h}
source "$root/tools/release/common.sh"
template=${TEMPLATE:-$templates/macos.zip}
profile=${PROFILE:-project-valley}
identity=${IDENTITY:-$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application: .*\)"/\1/p' | head -1)}
trial=no
[[ ${1:-} == --trial ]] && trial=yes

check_tools "$template"
[[ -n $identity ]] || fail "No \"Developer ID Application\" certificate in the keychain."

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
app="$work/image/Project Valley.app"
dmg="$root/dist/Project-Valley-$version.dmg"
mkdir -p "${app:h}" "${dmg:h}"
copy_commit "$work/source"
# Godot refuses to export for Apple processors without this format. The scenery does without it: every Mac with an
# Apple processor also reads the one of the packs.
sed -i '' 's|^\[rendering\]$|&\'$'\n''textures/vram_compression/import_etc2_astc=true|' "$work/source/godot/project.godot"

export_game "$work/source" macOS "$template" "$app"
# Keep the bundle, executable and resource pack names in sync if the exporter sanitizes the title.
title=$(/usr/libexec/PlistBuddy -c "Print CFBundleExecutable" "$app/Contents/Info.plist")
if [[ $title != "Project Valley" ]]; then
    mv "$app/Contents/MacOS/$title" "$app/Contents/MacOS/Project Valley"
    mv "$app/Contents/Resources/$title.pck" "$app/Contents/Resources/Project Valley.pck"
    /usr/libexec/PlistBuddy -c "Set CFBundleExecutable Project Valley" "$app/Contents/Info.plist"
fi
cp "$work/source/LICENSE" "$work/source/CREDITS.md" "$app/Contents/Resources/"  # several licences ask for it
"$work/source/tools/wheel/build.sh" "$app/Contents/Helpers/wheel_mac" > /dev/null

sign() { codesign --force --timestamp --options runtime --sign "$identity" "$@" }
echo "Signing…"
sign "$app/Contents/Helpers/wheel_mac"
sign "$app"
codesign --verify --strict --deep "$app"

# The approval of Apple is attached ("stapled") to the game and to its disk image: both then open without a network.
notarize() {
    xcrun notarytool submit "$1" --keychain-profile "$profile" --wait | tee "$work/notary"
    grep -q "status: Accepted" "$work/notary" || fail "Refused by Apple. Reasons: xcrun notarytool log ID --keychain-profile $profile"
}
if [[ $trial == no ]]; then
    echo "Notarizing the game…"
    ditto -c -k --keepParent "$app" "$work/game.zip"
    notarize "$work/game.zip"
    xcrun stapler staple "$app"
fi

echo "Making the disk image…"
ln -s /Applications "$work/image/Applications"
hdiutil create -quiet -ov -volname "Project Valley" -srcfolder "$work/image" -fs HFS+ -format ULFO "$dmg"
codesign --timestamp --sign "$identity" "$dmg"
if [[ $trial == no ]]; then
    echo "Notarizing the disk image…"
    notarize "$dmg"
    xcrun stapler staple "$dmg"
    spctl --assess --type open --context context:primary-signature "$dmg" || fail "This Mac would refuse the disk image."
fi
echo "$dmg: $(( $(stat -f %z "$dmg") / 1000000 )) MB, sha256 $(shasum -a 256 "$dmg" | cut -d' ' -f1)"
