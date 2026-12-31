#!/bin/zsh
# ./build.sh [папка]  -> Polka.app для всех (Intel и Apple Silicon)
# NAME, BUNDLE, SIGN и ARCHS можно переопределить переменными
set -e
cd "${0:A:h}"
NAME=${NAME:-Polka}; BUNDLE=${BUNDLE:-io.github.kosuss.polka}; SIGN=${SIGN:--}; VERSION=$(cat VERSION)
OUT="${1:-dist}"; mkdir -p "$OUT"; APP="${OUT:A}/$NAME.app"; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
for a in ${=ARCHS:-arm64 x86_64}; do swiftc -O -swift-version 5 -target $a-apple-macos14 src/*.swift -o "$T/bin-$a" & done
wait; lipo -create "$T"/bin-* -output "$T/bin"; strip -x "$T/bin" 2>/dev/null
mkdir "$T/i.iconset"
for s in 16 32 128 256 512; do
  sips -z $s $s icon.png --out "$T/i.iconset/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) icon.png --out "$T/i.iconset/icon_${s}x${s}@2x.png" >/dev/null
done
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$T/bin" "$APP/Contents/MacOS/$NAME"; iconutil -c icns "$T/i.iconset" -o "$APP/Contents/Resources/AppIcon.icns"
LANGS=$(for l in en ru uk de fr es it pt-BR pt-PT pl tr nl sv da nb fi cs sk hu ro el he ar hi th vi id ms ja ko zh-Hans zh-Hant zh-HK hr ca; do echo "<string>$l</string>"; done)
cat > "$APP/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>$NAME</string>
<key>CFBundleIdentifier</key><string>$BUNDLE</string>
<key>CFBundleExecutable</key><string>$NAME</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$VERSION</string>
<key>CFBundleVersion</key><string>$VERSION</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>CFBundleLocalizations</key><array>$LANGS</array>
<key>CFBundleAllowMixedLocalizations</key><true/>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
P
codesign --force -s "$SIGN" "$APP"; codesign --verify --strict "$APP"
echo "готово: $APP"
