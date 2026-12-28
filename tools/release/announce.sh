#!/bin/zsh
# Tells the installed games that the version of godot/project.godot is out: writes it into the lists of the packs, which
# they read at every start. To be run once its release is published; then commit and push packs/.
set -eu
cd "${0:A:h:h:h}"
version=$(sed -n 's/^config\/version="\(.*\)"/\1/p' godot/project.godot)
draft=$(gh release view "v$version" --json isDraft --jq .isDraft) || { echo "The release v$version does not exist." >&2; exit 1 }
[[ $draft == false ]] || { echo "The release v$version is still a draft." >&2; exit 1 }
for list in packs/*.json; do
    sed -i '' "s|^ \"program\": \"[^\"]*\"| \"program\": \"$version\"|" "$list"
done
git --no-pager diff --stat -- packs
