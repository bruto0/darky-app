#!/usr/bin/env bash
# Build a branded iOS IPA locally or on Codemagic.
#
# Usage:
#   ./tools/ios-build-brand.sh darky
#   ./tools/ios-build-brand.sh virage
#   ./tools/ios-build-brand.sh virage --prepare
#
# The script temporarily updates app/ios/Brand.xcconfig and the localized
# InfoPlist.strings, runs the Flutter build and copies the IPA to
# dist/ios/<Brand>-<version>.ipa. It restores the tracked files afterwards.
#
# With --prepare it only writes the brand config and localized strings and
# leaves them in place. Codemagic uses this before xcode-project use-profiles:
# that command resolves the bundle ID from Brand.xcconfig, so the brand must
# be selected before signing is configured.

set -euo pipefail

if [ "$#" -lt 1 ]; then
  echo "Usage: $0 {darky|virage} [flutter build ipa options...]" >&2
  exit 2
fi

BRAND_INPUT="$1"
shift

PREPARE_ONLY=0
if [ "${1:-}" = "--prepare" ]; then
  PREPARE_ONLY=1
  shift
fi

case "$(printf '%s' "$BRAND_INPUT" | tr '[:upper:]' '[:lower:]')" in
  darky|дарки)
    BRAND=darky
    BRAND_LABEL=Darky
    BUNDLE_ID=ru.impulsecrm.darky
    ICON_NAME=AppIcon
    ;;
  virage|вираж|halo|хало)
    BRAND=virage
    BRAND_LABEL=Virage
    BUNDLE_ID=ru.impulsecrm.virage
    ICON_NAME=AppIcon-Virage
    ;;
  *)
    echo "Unknown brand: $BRAND_INPUT" >&2
    exit 2
    ;;
esac

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_DIR="$ROOT_DIR/app"
BRAND_CONFIG="$APP_DIR/ios/Brand.xcconfig"
STRINGS_EN="$APP_DIR/ios/Runner/en.lproj/InfoPlist.strings"
STRINGS_RU="$APP_DIR/ios/Runner/ru.lproj/InfoPlist.strings"

BACKUP_DIR="$(mktemp -d)"
cp "$BRAND_CONFIG" "$BACKUP_DIR/Brand.xcconfig"
cp "$STRINGS_EN" "$BACKUP_DIR/en.strings"
cp "$STRINGS_RU" "$BACKUP_DIR/ru.strings"

restore() {
  cp "$BACKUP_DIR/Brand.xcconfig" "$BRAND_CONFIG"
  cp "$BACKUP_DIR/en.strings" "$STRINGS_EN"
  cp "$BACKUP_DIR/ru.strings" "$STRINGS_RU"
  rm -rf "$BACKUP_DIR"
}
trap restore EXIT

cat > "$BRAND_CONFIG" <<EOF
BRAND_BUNDLE_ID = $BUNDLE_ID
BRAND_ICON_NAME = $ICON_NAME
EOF

cp "$ROOT_DIR/brand/ios/$BRAND/en.lproj/InfoPlist.strings" "$STRINGS_EN"
cp "$ROOT_DIR/brand/ios/$BRAND/ru.lproj/InfoPlist.strings" "$STRINGS_RU"

if [ "$PREPARE_ONLY" -eq 1 ]; then
  # Keep the selected brand in the workspace for the following signing and
  # build steps; do not restore the previous brand on exit.
  trap - EXIT
  rm -rf "$BACKUP_DIR"
  echo "Prepared $BRAND_LABEL iOS settings: bundle ID $BUNDLE_ID, icon $ICON_NAME"
  exit 0
fi

VERSION="$(awk '/^version:/ {print $2; exit}' "$APP_DIR/pubspec.yaml")"
VERSION_FOR_FILE="${VERSION/+/-}"

cd "$APP_DIR"
flutter pub get

cd ios
pod install --repo-update
cd ..

flutter build ipa --release \
  --dart-define="BRAND=$BRAND" \
  "$@"

IPA="$(find "$APP_DIR/build/ios/ipa" -maxdepth 1 -name '*.ipa' -print | head -n 1)"
if [ -z "$IPA" ]; then
  echo "IPA not found in app/build/ios/ipa" >&2
  exit 1
fi

mkdir -p "$ROOT_DIR/dist/ios"
OUT="$ROOT_DIR/dist/ios/$BRAND_LABEL-$VERSION_FOR_FILE.ipa"
cp "$IPA" "$OUT"
echo "Brand: $BRAND"
echo "Bundle ID: $BUNDLE_ID"
echo "IPA: $OUT"
