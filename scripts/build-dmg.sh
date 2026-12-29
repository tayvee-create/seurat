#!/bin/zsh
# Builds Seurat for download: a universal (Apple silicon + Intel) Release build,
# signed with the "Developer ID Application" certificate in the keychain, packed
# as build/Seurat-<version>.dmg, then notarised by Apple and stapled, so it opens
# with no warning. Also copied to build/Seurat.dmg, a name that never changes, so
# the README's link to releases/latest/download/Seurat.dmg always gets the newest.
#
# Notarisation uses credentials saved once in the keychain with
# `xcrun notarytool store-credentials`; SEURAT_NOTARY_PROFILE names the profile
# (default notepad-notary, which works for any app on the team).
# SEURAT_SIGN_ID overrides the certificate.
set -e
cd "$(dirname "$0")/.."

SIGN_ID="${SEURAT_SIGN_ID:-$(security find-identity -v -p codesigning | awk -F'"' '/Developer ID Application/ { print $2; exit }')}"
PROFILE="${SEURAT_NOTARY_PROFILE:-notepad-notary}"
[[ -n "$SIGN_ID" ]] || { echo "No Developer ID Application certificate in the keychain."; exit 1; }

xcodegen generate >/dev/null
# The real folder, as build may be a link: Xcode's sandbox stops the Core ML models
# compiling when the path goes through one.
mkdir -p build
DERIVED="$(cd build && pwd -P)/dist"
rm -rf "$DERIVED"
# Built by Xcode, then signed here with the entitlements in dist.entitlements:
# the sandbox, files the user picks, and printing, as project.yml asks for. Xcode's
# own signature would also carry the debugger's get-task-allow entitlement, which
# notarisation refuses. Hardened runtime and a secure timestamp are required too.
xcodebuild -scheme Seurat -configuration Release -destination 'generic/platform=macOS' \
  -derivedDataPath "$DERIVED" ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO CODE_SIGN_IDENTITY=- \
  build | grep -E "error:|\*\* BUILD" || true
APP="$DERIVED/Build/Products/Release/Seurat.app"
[[ -d "$APP" ]] || { echo "Build failed."; exit 1; }
codesign --force --options runtime --timestamp --entitlements scripts/dist.entitlements --sign "$SIGN_ID" "$APP"
codesign --verify --strict --deep "$APP"
ENTITLEMENTS="$(codesign -d --entitlements - "$APP" 2>/dev/null)"
[[ "$ENTITLEMENTS" == *app-sandbox* && "$ENTITLEMENTS" != *get-task-allow* ]] \
  || { echo "The app's entitlements aren't right:"; echo "$ENTITLEMENTS"; exit 1; }
VERSION="$(defaults read "$APP/Contents/Info.plist" CFBundleShortVersionString)"
echo "Built and signed Seurat $VERSION ($(lipo -archs "$APP/Contents/MacOS/Seurat"))"

# Disk image: the app plus a shortcut to Applications to drag it onto.
DMG="build/Seurat-$VERSION.dmg"
STAGE="$(mktemp -d)"
ditto "$APP" "$STAGE/Seurat.app"
ln -s /Applications "$STAGE/Applications"
rm -f "$DMG"
hdiutil create -volname "Seurat $VERSION" -srcfolder "$STAGE" -format UDZO -ov "$DMG" >/dev/null
rm -rf "$STAGE"
codesign --force --timestamp --sign "$SIGN_ID" "$DMG"

echo "Sending to Apple for notarisation (usually a few minutes)…"
xcrun notarytool submit "$DMG" --keychain-profile "$PROFILE" --wait | tee /dev/stderr | grep -q "status: Accepted" \
  || { echo "Notarisation failed: see the log with xcrun notarytool log <id> --keychain-profile $PROFILE"; exit 1; }
xcrun stapler staple "$DMG"                     # so it checks out even offline
spctl --assess --type open --context context:primary-signature --verbose "$DMG"
cp "$DMG" build/Seurat.dmg
echo "Notarised $PWD/$DMG"
echo "Attach both to the release: gh release upload v$VERSION $DMG build/Seurat.dmg"
