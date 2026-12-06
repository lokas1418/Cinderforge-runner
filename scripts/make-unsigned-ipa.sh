#!/bin/sh
# Build an UNSIGNED iPadOS IPA. No signing, no provisioning.
# Requires macOS + Xcode + xcodegen. Safe to run in GitHub Actions.

set -eu

ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "xcodegen not found. brew install xcodegen" >&2
  exit 1
fi
if ! command -v xcodebuild >/dev/null 2>&1; then
  echo "xcodebuild not found. This script needs Xcode on macOS." >&2
  exit 1
fi

xcodegen generate --spec project.yml

DEST="${1:-$ROOT/dist}"
DERIVED="${DERIVED_DATA_PATH:-$ROOT/.build/DerivedData}"
mkdir -p "$DEST" "$DERIVED"

# Unsigned, device slice only. SideStore/SideInstaller will sign later.
xcodebuild \
  -project CinderforgeRunner.xcodeproj \
  -scheme CinderforgeRunner \
  -configuration Release \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -derivedDataPath "$DERIVED" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY= \
  CODE_SIGN_ENTITLEMENTS=app/CinderforgeRunner/CinderforgeRunner.entitlements \
  build

APP="$DERIVED/Build/Products/Release-iphoneos/Cinderforge.app"
if [ ! -d "$APP" ]; then
  echo "Build succeeded but Cinderforge.app was not at $APP" >&2
  find "$DERIVED/Build/Products" -name '*.app' -maxdepth 3 || true
  exit 1
fi

STAGE="$(mktemp -d)"
mkdir -p "$STAGE/Payload"
cp -R "$APP" "$STAGE/Payload/"
(
  cd "$STAGE"
  zip -qr "$DEST/Cinderforge-unsigned.ipa" Payload
)
rm -rf "$STAGE"

echo "Wrote $DEST/Cinderforge-unsigned.ipa"
ls -lh "$DEST/Cinderforge-unsigned.ipa"
