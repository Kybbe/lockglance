#!/usr/bin/env bash
# Builds LockGlance.app into ./build.
#   ./scripts/build-app.sh            build only
#   ./scripts/build-app.sh --install  build, copy to ~/Applications and (re)launch
#   ./scripts/build-app.sh --zip      build and zip it into ./build to send to someone
# Override BUNDLE_ID / SIGN_IDENTITY via env vars.
set -euo pipefail

cd "$(dirname "$0")/.."
APP_NAME="LockGlance"
BUNDLE_ID="${BUNDLE_ID:-io.github.lockglance}"
LOCAL_KEYCHAIN="$HOME/Library/Keychains/lockglance.keychain-db"
LOCAL_IDENTITY="LockGlance Local"
# Signing identity: $SIGN_IDENTITY if set, else the local one from scripts/create-signing-cert.sh, else ad-hoc ("-").
# Ad-hoc builds make macOS ask for Calendar/Photos/Automation again after every rebuild.
if [[ -z "${SIGN_IDENTITY:-}" ]]; then
    if [[ -f "$LOCAL_KEYCHAIN" ]]; then
        security unlock-keychain -p lockglance "$LOCAL_KEYCHAIN"
        SIGN_IDENTITY="$LOCAL_IDENTITY"
    else
        SIGN_IDENTITY="-"
        echo "note: ad-hoc signing; run scripts/create-signing-cert.sh once to keep permissions across rebuilds" >&2
    fi
fi
VERSION="${VERSION:-$(git describe --tags --always 2>/dev/null || echo 0.1.0)}"

swift build -c release
BIN="$(swift build -c release --show-bin-path)/LockGlance"

APP="build/$APP_NAME.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/LockGlance"
sed -e "s|__BUNDLE_ID__|$BUNDLE_ID|g" -e "s|__VERSION__|$VERSION|g" Resources/Info.plist > "$APP/Contents/Info.plist"

# The icon is drawn by the app itself (Sources/LockGlance/App/AppIcon.swift).
ICONSET="$(mktemp -d)/AppIcon.iconset"
"$BIN" --icon "$ICONSET"
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
rm -rf "$(dirname "$ICONSET")"

codesign --force --sign "$SIGN_IDENTITY" --options runtime \
    --entitlements Resources/LockGlance.entitlements "$APP" >/dev/null
echo "Built $APP ($VERSION)"

case "${1:-}" in
    --install)
        # /Applications when it's writable (admin accounts), else ~/Applications.
        DIR="/Applications"
        [[ -w "$DIR" ]] || DIR="$HOME/Applications"
        DEST="$DIR/$APP_NAME.app"
        pkill -f "$APP_NAME.app/Contents/MacOS/LockGlance" 2>/dev/null || true
        sleep 0.5
        # An earlier build installed in the other folder would also be registered with Launch Services.
        for OLD in "/Applications/$APP_NAME.app" "$HOME/Applications/$APP_NAME.app"; do
            [[ "$OLD" != "$DEST" && -d "$OLD" ]] && rm -rf "$OLD" && echo "Removed old copy at $OLD"
        done
        mkdir -p "$DIR"
        rm -rf "$DEST"
        cp -R "$APP" "$DEST"
        open "$DEST"
        echo "Installed to $DEST and launched"
        ;;
    --zip)
        (cd build && rm -f "$APP_NAME.zip" && ditto -c -k --keepParent "$APP_NAME.app" "$APP_NAME.zip")
        echo "Zipped to build/$APP_NAME.zip"
        ;;
esac
