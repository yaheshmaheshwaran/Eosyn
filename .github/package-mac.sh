#!/bin/bash
# Checks the Mac app's signature and puts it in a disk image: package-mac.sh <Eosyn.app> <output.dmg>
set -euo pipefail
app=$1 dmg=$2
codesign --verify --deep --strict "$app"
# This entitlement lets other programs read the app's memory, where the user's API key is.
for part in "$app" "$app"/Contents/PlugIns/*.appex; do
  entitlements=$(codesign -d --entitlements - "$part" 2>/dev/null)
  if grep -q get-task-allow <<< "$entitlements"; then echo "Debug build, do not share: $part"; exit 1; fi
  if ! grep -q app-sandbox <<< "$entitlements"; then echo "Not sandboxed: $part"; exit 1; fi
done
folder=$(mktemp -d)
trap 'rm -rf "$folder"' EXIT
ditto "$app" "$folder/$(basename "$app")"
ln -s /Applications "$folder/Applications"
hdiutil create -quiet -volname Eosyn -srcfolder "$folder" -format UDZO -ov "$dmg"
echo "Created $dmg"
