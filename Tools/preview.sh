#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
swiftc -D FULL "$@" $(find Sources -name '*.swift' ! -name 'App.swift') Tests/Preview.swift -o build/preview
build/preview
for image in unlock lock-ocean lock-graphite lock-violet lock-dark gear skins security edit-glass edit-small violet-keys setup empty accounts small-dark form keys no-keys key-reveal key-form key-edit key-edit-dark review; do
    if [ -e "build/$image.png" ]; then
        sips -Z 1060 "build/$image.png" --out "build/$image-check.png" > /dev/null
    fi
done
