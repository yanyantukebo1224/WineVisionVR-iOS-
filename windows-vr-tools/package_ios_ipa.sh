#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd -P)"
RUNTIME="${AVPPLAY_RUNTIME_SOURCE:-$ROOT/runtime-source-ios}"
DERIVED="${AVPPLAY_IOS_DERIVED_DATA:-$ROOT/.build-ios-vr}"
CONFIGURATION="${AVPPLAY_IOS_CONFIGURATION:-Debug}"
APP="$DERIVED/Build/Products/${CONFIGURATION}-iphoneos/WineVision VR.app"
ENTITLEMENTS="$ROOT/visionos-windows-vr/Resources/VisionOSWindowsVR.entitlements"
DIST="$ROOT/dist"
IPA="$DIST/WineVisionVR-iOS.ipa"

[[ -f "$RUNTIME/AVPPLAY_SOURCE_PROVENANCE.json" ]] || { echo "Missing prepared Madeira iOS runtime overlay." >&2; exit 1; }
[[ -s "$ENTITLEMENTS" ]] || { echo "Missing JIT entitlements: $ENTITLEMENTS" >&2; exit 1; }
command -v codesign >/dev/null
command -v zip >/dev/null

# The app build script validates all native FEX/Wine/DXMT archives before
# invoking XcodeGen and xcodebuild. Debug is intentional: Madeira documents
# guest crashes in Release configurations for this runtime profile.
AVPPLAY_ALLOW_IOS_APP_BUILD=1 \
AVPPLAY_RUNTIME_SOURCE="$RUNTIME" \
AVPPLAY_IOS_CONFIGURATION="$CONFIGURATION" \
AVPPLAY_IOS_DERIVED_DATA="$DERIVED" \
bash "$ROOT/windows-vr-tools/build_ios_app.sh"

[[ -d "$APP" ]] || { echo "Xcode completed without producing $APP" >&2; exit 1; }

# Xcode builds unsigned for reproducible CI. Sign embedded code first, then
# sign the app with the same JIT/memory entitlements requested by Madeira.
if [[ -d "$APP/Frameworks" ]]; then
  while IFS= read -r framework; do
    codesign --force --sign - --timestamp=none "$framework"
  done < <(find "$APP/Frameworks" -type d -name '*.framework' -prune | sort -r)
  while IFS= read -r dylib; do
    codesign --force --sign - --timestamp=none "$dylib"
  done < <(find "$APP/Frameworks" -type f -name '*.dylib' | sort -r)
fi
codesign --force --sign - --timestamp=none --entitlements "$ENTITLEMENTS" "$APP"
codesign --verify --deep --strict "$APP"
codesign -d --entitlements :- "$APP" 2>&1 | grep -q 'com.apple.security.cs.allow-jit' || {
  echo "The app signature does not contain the allow-jit entitlement." >&2
  exit 1
}

rm -rf "$DIST/Payload"
mkdir -p "$DIST/Payload"
ditto "$APP" "$DIST/Payload/WineVision VR.app"
rm -f "$IPA"
(
  cd "$DIST"
  /usr/bin/zip -qry WineVisionVR-iOS.ipa Payload
)
rm -rf "$DIST/Payload"
[[ -s "$IPA" ]] || { echo "IPA packaging failed." >&2; exit 1; }
unzip -tq "$IPA" >/dev/null
python3 - "$IPA" <<'PY'
import pathlib, sys, zipfile
ipa = pathlib.Path(sys.argv[1])
with zipfile.ZipFile(ipa) as archive:
    names = archive.namelist()
    apps = [name for name in names if name.endswith(".app/Info.plist")]
    if not apps:
        raise SystemExit("IPA does not contain an app Info.plist")
    if not any("WindowsRuntimePlugin.framework/" in name for name in names):
        raise SystemExit("IPA does not embed WindowsRuntimePlugin.framework")
    if not any("WindowsVRNativeBridge.framework/" in name for name in names):
        raise SystemExit("IPA does not embed WindowsVRNativeBridge.framework")
print(f"Validated {ipa.name}: {ipa.stat().st_size} bytes")
PY
