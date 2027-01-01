#!/bin/zsh
# ./release.sh -> dist/Polka-<версия>.dmg
set -e
cd "${0:A:h}"; V=$(cat VERSION); zsh build.sh dist
T=$(mktemp -d); trap 'hdiutil detach "/Volumes/Polka" -quiet 2>/dev/null; rm -rf "$T"' EXIT
mkdir -p "$T/d/.background"; cp -R dist/Polka.app "$T/d/"; ln -s /Applications "$T/d/Applications"; swift dmgbg.swift "$T/d/.background/bg.png"
hdiutil create -quiet -volname Polka -srcfolder "$T/d" -fs HFS+ -format UDRW "$T/rw.dmg"
hdiutil attach -quiet -noautoopen "$T/rw.dmg"
osascript <<'A'
tell application "Finder" to tell disk "Polka"
  open
  set w to container window
  set current view of w to icon view
  set toolbar visible of w to false
  set statusbar visible of w to false
  set bounds of w to {300, 200, 900, 608}
  set o to icon view options of w
  set arrangement of o to not arranged
  set icon size of o to 112
  set background picture of o to file ".background:bg.png"
  set position of item "Polka.app" of w to {160, 200}
  set position of item "Applications" of w to {440, 200}
  update without registering applications
  delay 1
  close
end tell
A
sync; hdiutil detach -quiet "/Volumes/Polka"
hdiutil convert -quiet -ov "$T/rw.dmg" -format UDZO -imagekey zlib-level=9 -o "dist/Polka-$V.dmg"
# signature for in-app updates: without it installed copies ignore the release
K=~/.polka_update_key; [[ -f $K ]] && swift sign.swift $K "dist/Polka-$V.dmg" && echo "signed"
ls -lh "dist/Polka-$V.dmg" | awk '{print $5}'; shasum -a 256 "dist/Polka-$V.dmg"
