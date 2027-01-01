#!/bin/bash
set -eu
cd "$(dirname "$0")"
plutil -lint Info.plist
./test.sh --tags
./build.sh
codesign --verify --strict --verbose=2 Cove.app
du -sh Cove.app
