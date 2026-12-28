#!/bin/zsh
# Compiles the steering wheel program for this Mac into godot/native/. Needs Apple's developer tools (xcode-select --install).
cd "${0:h}" && mkdir -p ../../godot/native && clang -O2 -Wall -Wno-unused-parameter -framework IOKit -framework CoreFoundation -o ../../godot/native/wheel_mac wheel_mac.c && echo "godot/native/wheel_mac: ready"
