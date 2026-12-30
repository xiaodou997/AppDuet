#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version="$(cat VERSION)"
[[ "$version" =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]] || { echo 'Invalid VERSION' >&2; exit 1; }
# v0.4.0 used build 5. Later versions encode major/minor/patch in increasing order.
IFS=. read -r major minor patch <<< "$version"
(( major < 100 && minor < 100 && patch < 100 )) || { echo "Invalid build version" >&2; exit 1; }
number=$((major * 10000 + minor * 100 + patch))
out="$PWD"
archs=()
if [[ ${1:-} == --universal ]]; then
    shift
    archs=(--arch arm64 --arch x86_64)
fi
if [[ $# == 2 && $1 == --output-dir ]]; then
    out="$(cd "$2" && pwd -P)"
    shift 2
fi
[[ $# == 0 ]] || { echo 'Usage: scripts/build.sh [--universal] [--output-dir existing-directory]' >&2; exit 2; }
app="$out/AppDuet.app"
if [[ -L "$app" ]] || { [[ -e "$app" ]] && [[ "$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist" 2>/dev/null || true)" != "local.dualmac.manager" ]]; }; then
    echo 'Refusing to overwrite an unrelated application.' >&2
    exit 1
fi
swift build -c release ${archs[@]+"${archs[@]}"}
bin="$(swift build -c release ${archs[@]+"${archs[@]}"} --show-bin-path)"
mkdir -p .build/icons
"$bin/DualMac" --cli manager-icon
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
install -m 644 LICENSE "$app/Contents/Resources/LICENSE"
install -m 644 .build/icons/DualMac.icns "$app/Contents/Resources/DualMac.icns"
install -m 755 "$bin/DualMac" "$app/Contents/MacOS/DualMac"
# Strip the staged executable only. Object paths in the SwiftPM debug map can
# include the builder's home directory. Sign the resulting bundle below.
xcrun strip -S -x "$app/Contents/MacOS/DualMac"
for lang in en zh-Hans; do
    target="$app/Contents/Resources/$lang.lproj"
    mkdir -p "$target"
    src="Sources/DualCore/Resources/$lang.lproj/Localizable.strings"
    plutil -lint "$src"
    install -m 644 "$src" "$target/Localizable.strings"
done
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
<key>CFBundleName</key><string>AppDuet</string>
<key>CFBundleDisplayName</key><string>AppDuet</string>
<key>CFBundleIdentifier</key><string>local.dualmac.manager</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleExecutable</key><string>DualMac</string>
<key>CFBundleIconFile</key><string>DualMac.icns</string>
<key>CFBundleVersion</key><string>$number</string>
<key>CFBundleShortVersionString</key><string>$version</string>
<key>NSHumanReadableCopyright</key><string>Copyright © 2026 AppDuet contributors. MIT License.</string>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>CFBundleLocalizations</key><array><string>en</string><string>zh-Hans</string></array>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>NSPrincipalClass</key><string>NSApplication</string>
<key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
codesign --force --sign - --options runtime "$app"
codesign --verify --deep --strict "$app"
echo "Built $app"
