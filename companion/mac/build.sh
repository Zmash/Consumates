#!/bin/bash
# Builds "Consumates Companion.app". Needs a Mac with the .NET 10 SDK.
# companion/mac/build.sh <version, "" = the add-on's> <app to write> <arm64|x64> [more for dotnet publish]
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
version="${1:-}"; app="${2:?app to write}"; arch="${3:?arm64 or x64}"; shift 3
[ -n "$version" ] || version="$(sed -nE 's/^## Version:[[:space:]]*([0-9.]+).*/\1/p' "$here/../../Consumates/Consumates.toc")"
work="$(mktemp -d)"
trap 'rm -rf "${work:?}"' EXIT
dotnet publish "$here/Companion.csproj" -c Release -r "osx-$arch" -p:Version="$version" -o "$work/out" --nologo -v quiet "$@"
new="$work/new.app"
mkdir -p "$new/Contents/MacOS" "$new/Contents/Resources" "$work/icon.iconset"
cp "$work/out/ConsumatesCompanion" "$work"/out/*.dylib "$new/Contents/MacOS/"
for size in 16 32 128 256; do sips -s format png -z $size $size "$here/../companion.ico" --out "$work/icon.iconset/icon_${size}x${size}.png" >/dev/null; done
iconutil -c icns "$work/icon.iconset" -o "$new/Contents/Resources/icon.icns"
cat > "$new/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Consumates Companion</string>
<key>CFBundleIdentifier</key><string>com.zmash.consumates.companion</string>
<key>CFBundleExecutable</key><string>ConsumatesCompanion</string>
<key>CFBundleIconFile</key><string>icon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$version</string>
<key>CFBundleVersion</key><string>$version</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --deep --sign - "$new" # no Apple account: signed for this build only, macOS asks once
mkdir -p "$(dirname "$app")"
[ ! -e "$app" ] || rm -rf "${app:?}"
ditto "$new" "$app"
echo "Consumates Companion $version ($arch) -> $app"
