#!/bin/bash
# Build FluidVoice from source (SPM, no Xcode needed) and install to /Applications.
# Usage: scripts/dev-install.sh [--no-launch]
set -euo pipefail
cd "$(dirname "$0")/.."

echo "==> swift build -c release"
swift build -c release

APP=.build/FluidVoice.app
BIN=.build/release/FluidVoice
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks"
cp "$BIN" "$APP/Contents/MacOS/FluidVoice"

# Bundle SPM-built frameworks (ESpeakNG from FluidAudio) and point rpath at them.
for fw in .build/arm64-apple-macosx/release/*.framework; do
  [ -d "$fw" ] && cp -R "$fw" "$APP/Contents/Frameworks/"
done
install_name_tool -add_rpath "@executable_path/../Frameworks" "$APP/Contents/MacOS/FluidVoice" 2>/dev/null || true

# Substitute the Xcode build-setting variables the plist expects.
sed -e 's/\$(PRODUCT_NAME)/FluidVoice/g' \
    -e 's/\$(PRODUCT_BUNDLE_IDENTIFIER)/com.FluidApp.app/g' \
    -e 's/\$(MACOSX_DEPLOYMENT_TARGET)/14.0/g' \
    Info.plist > "$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Add :CFBundleExecutable string FluidVoice" "$APP/Contents/Info.plist" 2>/dev/null || \
  /usr/libexec/PlistBuddy -c "Set :CFBundleExecutable FluidVoice" "$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Add :CFBundlePackageType string APPL" "$APP/Contents/Info.plist" 2>/dev/null || true

# Stable identity keeps the TCC accessibility/mic grants across rebuilds
# (ad-hoc signing changes the code hash every build and macOS drops them).
SIGN_ID="FluidVoice Dev Signing"
if security find-identity -p codesigning -v | grep -q "$SIGN_ID"; then
  codesign --force --deep -s "$SIGN_ID" "$APP"
else
  echo "warn: '$SIGN_ID' identity not found, ad-hoc signing (permissions will need re-granting)"
  codesign --force --deep -s - "$APP"
fi

echo "==> installing to /Applications (replacing existing)"
pkill -x FluidVoice 2>/dev/null || true
rm -rf /Applications/FluidVoice.app
cp -R "$APP" /Applications/

if [ "${1:-}" != "--no-launch" ]; then
  open /Applications/FluidVoice.app
  sleep 3
  pgrep -x FluidVoice >/dev/null && echo "==> FluidVoice running (fork build)" || { echo "==> LAUNCH FAILED"; exit 1; }
fi
