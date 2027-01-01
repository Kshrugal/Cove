#!/bin/bash
set -eu
cd "$(dirname "$0")"
out=Cove.app/Contents
mkdir -p "$out/MacOS" "$out/Resources" .build/Cove.iconset
cp Info.plist "$out/"
export CLANG_MODULE_CACHE_PATH="${CLANG_MODULE_CACHE_PATH:-$PWD/.build/modules}"
swift icon.swift
architectures=("$(uname -m)")
if [[ "${UNIVERSAL:-0}" == 1 ]]; then
  architectures=(arm64 x86_64)
fi
slices=()
for arch in "${architectures[@]}"; do
  echo "Building Cove for $arch"
  swiftc -O -module-cache-path "$CLANG_MODULE_CACHE_PATH" -file-prefix-map "$PWD=." \
    -target "$arch-apple-macos14.0" Model.swift Organize.swift Glass.swift Windows.swift \
    Media.swift Controls.swift Cove.swift -o ".build/Cove-$arch"
  slices+=(".build/Cove-$arch")
done
lipo -create "${slices[@]}" -output .build/Cove
mv .build/Cove "$out/MacOS/Cove"
codesign --force --sign - Cove.app
