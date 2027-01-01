#!/bin/bash
set -eu
cd "$(dirname "$0")"
out=Cove.app/Contents
mkdir -p "$out/MacOS" "$out/Resources" .build/Cove.iconset
cp Info.plist "$out/"
export CLANG_MODULE_CACHE_PATH="$PWD/.build/modules"
swift icon.swift
swiftc -O -module-cache-path .build/modules -target "$(uname -m)-apple-macos14.0" Model.swift Organize.swift Glass.swift Windows.swift Media.swift Controls.swift Cove.swift -o "$out/MacOS/Cove"
codesign --force --sign - Cove.app
