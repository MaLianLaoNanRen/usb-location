#!/usr/bin/env bash
set -euo pipefail

root=$(cd -- "$(dirname -- "$0")/.." && pwd)
version=v0.1.68
checksum=c9eccdd1942de756d746a2569d93302774ab0eff1cff314ec8118f768b3d8dc7
name="idevice-xcframework-$version.zip"
vendor="$root/USBLocationMobile/Vendor"
framework="$vendor/IDevice.xcframework"
if [[ -r "$framework/Info.plist" && -r "$framework/ios-arm64/libidevice_ffi.a" &&
      -r "$framework/ios-arm64_x86_64-simulator/idevice-ios-sim.a" &&
      -r "$framework/.archive-sha256" && "$(cat "$framework/.archive-sha256")" == "$checksum" ]]; then
    printf 'IDevice %s is ready.\n' "$version"
    exit 0
fi
if [[ -e "$framework" || -L "$framework" ]]; then
    printf 'Move the existing IDevice.xcframework out of %s before preparing %s.\n' "$vendor" "$version" >&2
    exit 1
fi

mkdir -p "$vendor"
stage=$(mktemp -d "$vendor/.prepare.XXXXXX")
trap 'rm -rf -- "$stage"' EXIT
archive="${1:-$stage/$name}"
if [[ $# == 0 ]]; then
    curl --proto '=https' --proto-redir '=https' -fsSL --retry 2 --output "$archive" \
        "https://github.com/jkcoxson/idevice/releases/download/$version/$name"
fi
actual=$(shasum -a 256 < "$archive" | cut -d ' ' -f 1)
if [[ "$actual" != "$checksum" ]]; then
    printf 'Unexpected SHA-256 for %s.\n' "$name" >&2
    exit 1
fi

unzip -q "$archive" 'swift/IDevice.xcframework/*' -d "$stage"
test -f "$stage/swift/IDevice.xcframework/Info.plist"
printf '%s\n' "$checksum" > "$stage/swift/IDevice.xcframework/.archive-sha256"
mv "$stage/swift/IDevice.xcframework" "$framework"
printf 'IDevice %s is ready.\n' "$version"
