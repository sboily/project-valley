#!/bin/zsh
# Compiles the steering wheel program for this Mac into godot/native/, or into the file given. Needs Apple's developer
# tools (xcode-select --install).
set -eu
here=${0:A:h}
out=${1:-$here/../../godot/native/wheel_mac}
mkdir -p "${out:h}"
clang -O2 -Wall -Wno-unused-parameter -mmacosx-version-min=11.0 -framework IOKit -framework CoreFoundation -o "$out" "$here/wheel_mac.c"
echo "${out:A}: ready"
