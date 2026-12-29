#!/bin/zsh
set -eu
cd "$(dirname "$0")"
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
app="$stage/RouteSwitch.app"
mkdir -p "$app/Contents/"{MacOS,Resources}
./scripts/profiles.sh "$app/Contents/Resources/"
cp Resources/Flags.plist Resources/FlagIcons-LICENSE.txt "$app/Contents/Resources/"
mkdir "$stage/RouteSwitch.iconset"
swiftc -parse-as-library Brand.swift Icon.swift -o "$stage/icon"
"$stage/icon" "$stage/RouteSwitch.iconset"
iconutil -c icns "$stage/RouteSwitch.iconset" -o "$app/Contents/Resources/RouteSwitch.icns"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>RouteSwitch</string>
<key>CFBundleIdentifier</key><string>local.biel.RouteSwitchFree</string>
<key>CFBundleName</key><string>RouteSwitch</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleIconFile</key><string>RouteSwitch.icns</string>
<key>CFBundleShortVersionString</key><string>3.6</string>
<key>CFBundleVersion</key><string>21</string>
<key>LSUIElement</key><true/>
<key>LSMinimumSystemVersion</key><string>15.0</string>
</dict></plist>
PLIST
swiftc -target arm64-apple-macos15 -O Vault.swift Catalog.swift Config.swift Probe.swift RoutingProtocol.swift RouterClient.swift Engine.swift Atlas.swift Globe.swift Brand.swift Controls.swift Locations.swift VPN.swift UI.swift -o "$app/Contents/MacOS/RouteSwitch"
xattr -dr com.apple.FinderInfo "$app" 2>/dev/null || true
identity=${SIGNING_IDENTITY:-$(security find-identity -v -p codesigning | awk '/Apple Development:/{print $2; exit}')}
[[ -n "$identity" ]] || { echo "Apple Development signing identity required for Keychain continuity"; exit 1; }
helper="$app/Contents/MacOS/RouteSwitchHelper"
mkdir -p "$app/Contents/Library/LaunchDaemons"
cp local.biel.RouteSwitchFree.router.plist "$app/Contents/Library/LaunchDaemons/"
swiftc -target arm64-apple-macos15 -O Catalog.swift Config.swift RoutingProtocol.swift RouterDaemon.swift -o "$helper"
codesign --force --options runtime --timestamp=none -s "$identity" -i local.biel.RouteSwitchFree.router "$helper"
codesign --force --options runtime --timestamp=none -s "$identity" "$app"
codesign --verify --deep --strict "$app"
mkdir -p dist
ditto -c -k --norsrc --keepParent "$app" "$stage/RouteSwitch.zip"
mv "$stage/RouteSwitch.zip" dist/RouteSwitch.zip
