#!/bin/bash
# Syphon Viewer — build script
# Kaynakları derler, Syphon.framework'ü Transmit bundle'dan kopyalar,
# ~/Applications/SyphonViewer.app olarak kurar.
#
#   ./build.sh                                   # ad-hoc imza (yerel kullanım)
#   SIGN_ID="Developer ID Application: Ad (TEAMID)" ./build.sh
#   SIGN_ID=... NOTARY_PROFILE=boarder-notary ./build.sh    # notarize + staple
#
# Notarizasyon için tek seferlik kurulum:
#   xcrun notarytool store-credentials <profil> --apple-id you@example.com \
#         --team-id TEAMID --password <app-specific-password>
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
APP="$HOME/Applications/SyphonViewer.app"
FW="$APP/Contents/Frameworks/Syphon.framework"
FWSRC='/Library/Application Support/Adobe/Common/Plug-ins/7.0/MediaCore/Syphon Transmit.bundle/Contents/Frameworks/Syphon.framework'
SIGN_ID="${SIGN_ID:--}"           # "-" = ad-hoc
NOTARY_PROFILE="${NOTARY_PROFILE:-}"

echo "▸ bundle hazırlanıyor"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Frameworks" "$APP/Contents/Resources"
cp -R "$FWSRC" "$APP/Contents/Frameworks/"
cp "$ROOT/Info.plist" "$APP/Contents/Info.plist"

echo "▸ derleniyor"
swiftc "$ROOT/main.swift" \
  -import-objc-header "$ROOT/bridging.h" \
  -swift-version 5 -O \
  -F "$APP/Contents/Frameworks" \
  -framework Syphon -framework AppKit -framework Metal -framework MetalKit \
  -o "$APP/Contents/MacOS/SyphonViewer"

# Framework Adobe imzasıyla geliyor; kendi imzamızla değiştiriyoruz.
# İç içe kod önce, bundle en son imzalanır — --deep kullanılmaz.
echo "▸ imzalanıyor: $SIGN_ID"
if [[ "$SIGN_ID" == "-" ]]; then
  codesign --force --sign - "$FW"
  codesign --force --sign - "$APP"
else
  codesign --force --options runtime --timestamp --sign "$SIGN_ID" "$FW"
  codesign --force --options runtime --timestamp --sign "$SIGN_ID" "$APP"
fi
codesign --verify --strict --verbose=2 "$APP"

if [[ -n "$NOTARY_PROFILE" && "$SIGN_ID" != "-" ]]; then
  ZIP="$(mktemp -d)/SyphonViewer.zip"
  ditto -c -k --keepParent "$APP" "$ZIP"
  echo "▸ notarize ediliyor (profil $NOTARY_PROFILE)"
  xcrun notarytool submit "$ZIP" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$APP"
  rm -rf "$(dirname "$ZIP")"
  echo "▸ staple tamam"
fi

echo "OK: $APP"
