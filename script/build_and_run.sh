#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mode="${1:-run}"
case "$mode" in run|--build|--verify) ;; *) echo "usage: $0 [run|--build|--verify]" >&2; exit 2 ;; esac
name="InkframePublic"
bundle="$PWD/dist/Inkframe Public.app"
if pgrep -x "$name" >/dev/null; then
    echo "Quit Inkframe Public after your current work finishes, then run this script again." >&2
    exit 1
fi
swift build -c release --product "$name"
binary="$(swift build -c release --show-bin-path)/$name"
mkdir -p dist
stage="$(mktemp -d "$PWD/dist/stage.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
target="$stage/Inkframe Public.app"
mkdir -p "$target/Contents/MacOS" "$target/Contents/Resources"
install -m 755 "$binary" "$target/Contents/MacOS/$name"
# Strip Swift debug paths from the staged copy before signing.
xcrun strip -S "$target/Contents/MacOS/$name" 2>"$stage/strip.log" || {
    echo "Could not remove build paths from the app." >&2
    exit 1
}
cat >"$target/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
    <key>CFBundleIdentifier</key><string>org.inkframe.public</string>
    <key>CFBundleDisplayName</key><string>Inkframe Public</string>
    <key>CFBundleName</key><string>Inkframe Public</string>
    <key>CFBundleExecutable</key><string>InkframePublic</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundleDocumentTypes</key><array><dict>
        <key>CFBundleTypeName</key><string>Inkframe Public Draft</string>
        <key>CFBundleTypeRole</key><string>Editor</string>
        <key>CFBundleTypeExtensions</key><array><string>inkframepublic</string></array>
    </dict></array>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.2.7</string>
    <key>CFBundleVersion</key><string>10</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSPrincipalClass</key><string>NSApplication</string>
</dict></plist>
PLIST
swift script/icon.swift "$stage/AppIcon.iconset"
iconutil -c icns "$stage/AppIcon.iconset" -o "$target/Contents/Resources/AppIcon.icns"
(
    cd "$stage"
    codesign --force --sign - "Inkframe Public.app"
    codesign --verify --deep --strict "Inkframe Public.app"
)
python3 script/check_privacy.py --bundle "$target"
if [[ -e "$bundle" ]]; then
    [[ ! -L "$bundle" && "$(plutil -extract CFBundleIdentifier raw "$bundle/Contents/Info.plist")" == org.inkframe.public ]] || exit 1
    mv "$bundle" "$stage/previous.app"
fi
mv "$target" "$bundle"
echo "Built dist/Inkframe Public.app"
if [[ "$mode" == --build ]]; then exit 0; fi
/usr/bin/open "$bundle"
if [[ "$mode" == --verify ]]; then
    sleep 2
    pgrep -x "$name"
fi
