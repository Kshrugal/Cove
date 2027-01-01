#!/bin/bash
# Build an ad hoc signed universal image from a clean source staging area.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build
root="$PWD"
version=$(plutil -extract CFBundleShortVersionString raw Info.plist)
name="Cove-$version-universal.dmg"
stage=$(mktemp -d "$root/.build/release.XXXXXXXX")
mount="$stage/mount"
cleanup() {
  if [[ -d "$mount/Cove.app" ]]; then
    hdiutil detach "$mount" || return 1
  fi
  if [[ "$stage" == "$root/.build/release."* ]]; then rm -rf "$stage"; fi
}
trap cleanup EXIT
mkdir "$stage/src" "$stage/image" "$mount"
cp *.swift Info.plist verify.sh test.sh build.sh "$stage/src/"
export CLANG_MODULE_CACHE_PATH="$root/.build/modules"
UNIVERSAL=1 "$stage/src/verify.sh"
app="$stage/image/Cove.app"
ditto --noextattr --norsrc "$stage/src/Cove.app" "$app"
ln -s /Applications "$stage/image/Applications"
cp "$app/Contents/Resources/Cove.icns" "$stage/image/.VolumeIcon.icns"
SetFile -a C "$stage/image"
hdiutil create -quiet -fs HFS+ -format UDZO -volname "Cove $version" -srcfolder "$stage/image" "$stage/$name"
hdiutil verify -quiet "$stage/$name"
hdiutil attach -readonly -nobrowse -noautoopen -mountpoint "$mount" "$stage/$name"
[[ "$(readlink "$mount/Applications")" == /Applications ]]
[[ "$(plutil -extract CFBundleShortVersionString raw "$mount/Cove.app/Contents/Info.plist")" == "$version" ]]
binary="$mount/Cove.app/Contents/MacOS/Cove"
lipo -archs "$binary"
for arch in arm64 x86_64; do
  lipo "$binary" -verify_arch "$arch"
done
codesign --verify --strict --all-architectures --verbose=2 "$mount/Cove.app"
diff -qr "$app" "$mount/Cove.app"
hdiutil detach "$mount"
mv "$stage/$name" ".build/$name"
cd .build
shasum -a 256 "$name" > "$name.sha256"
shasum -a 256 -c "$name.sha256"
