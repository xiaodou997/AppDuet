#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app="$PWD/双开.app"
if [[ -e "$app" ]] && [[ "$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist" 2>/dev/null || true)" != "local.dualmac.manager" ]]; then
    echo '已有同名应用，不会覆盖。' >&2
    exit 1
fi
swift build -c release
bin="$(swift build -c release --show-bin-path)"
mkdir -p .build/icons
"$bin/DualMac" --cli manager-icon
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
install -m 644 .build/icons/DualMac.icns "$app/Contents/Resources/DualMac.icns"
install -m 755 "$bin/DualMac" "$app/Contents/MacOS/DualMac"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
<key>CFBundleName</key><string>双开</string>
<key>CFBundleDisplayName</key><string>双开</string>
<key>CFBundleIdentifier</key><string>local.dualmac.manager</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleExecutable</key><string>DualMac</string>
<key>CFBundleIconFile</key><string>DualMac.icns</string>
<key>CFBundleVersion</key><string>2</string>
<key>CFBundleShortVersionString</key><string>0.2.0</string>
<key>CFBundleDevelopmentRegion</key><string>zh-Hans</string>
<key>CFBundleLocalizations</key><array><string>zh-Hans</string></array>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>NSPrincipalClass</key><string>NSApplication</string>
<key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
codesign --force --sign - --options runtime "$app"
codesign --verify --deep --strict "$app"
echo "已生成 $app"
