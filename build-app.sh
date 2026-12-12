#!/bin/sh
set -eu
cd "$(dirname "$0")"
swift build -c release
sh build-icons.sh
APP="dist/DuoIcon.app"
# Start from an empty bundle so files removed from the project do not linger.
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
mkdir -p "$APP/Contents/Resources"
cp Assets/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp Assets/favicon.ico "$APP/Contents/Resources/favicon.ico"
cp .build/release/DuoIcon "$APP/Contents/MacOS/DuoIcon"
# Keep SwiftPM resources available after moving the app away from this checkout.
cp -R .build/release/DuoIcon_DuoIcon.bundle "$APP/Contents/Resources/"
for lang in en ko; do
    mkdir -p "$APP/Contents/Resources/$lang.lproj"
    cp "Sources/DuoIcon/Resources/$lang.lproj/InfoPlist.strings" "$APP/Contents/Resources/$lang.lproj/"
done
cp Info.plist "$APP/Contents/Info.plist"
# Sign with a certificate so macOS keeps the Accessibility permission across
# rebuilds; an ad-hoc signature changes with every build. Order of preference:
#   1. DUOICON_SIGN_IDENTITY (a name or SHA-1 hash; "-" forces ad-hoc)
#   2. the first Apple Development identity in the keychain
#   3. ad-hoc, with a warning
# Identity names contain the account email, so they are never printed.
# Hardened Runtime stays off: it would need a Location entitlement for Wi-Fi names.
if [ -n "${DUOICON_SIGN_IDENTITY:-}" ]; then
    SIGN_IDENTITY="$DUOICON_SIGN_IDENTITY"
    echo "Signing with the identity from DUOICON_SIGN_IDENTITY"
else
    SIGN_IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null \
        | awk '/"Apple Development: / { print $2; exit }')"
    if [ -n "$SIGN_IDENTITY" ]; then
        echo "Signing with an Apple Development certificate from the keychain"
    else
        SIGN_IDENTITY="-"
        echo "warning: no Apple Development certificate found; signing ad-hoc." >&2
        echo "warning: Accessibility access must be granted again after every rebuild." >&2
    fi
fi
codesign --force --sign "$SIGN_IDENTITY" "$APP"
printf 'Built %s/%s\n' "$PWD" "$APP"
