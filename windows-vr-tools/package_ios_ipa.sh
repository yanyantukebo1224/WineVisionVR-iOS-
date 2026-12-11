#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd -P)"
RUNTIME="${AVPPLAY_RUNTIME_SOURCE:-$ROOT/runtime-source-ios}"
DERIVED="${AVPPLAY_IOS_DERIVED_DATA:-$ROOT/.build-ios-vr}"
CONFIGURATION="${AVPPLAY_IOS_CONFIGURATION:-Debug}"
SIGN="${AVPPLAY_SIGN_APP:-0}"
TEAM="${AVPPLAY_DEVELOPMENT_TEAM:-}"
APP="$DERIVED/Build/Products/${CONFIGURATION}-iphoneos/WineVision VR.app"
ENTITLEMENTS="$ROOT/visionos-windows-vr/Resources/WineVisionIOS.entitlements"
DIST="$ROOT/dist"

case "$SIGN" in
  0) IPA="$DIST/WineVisionVR-iOS-unsigned.ipa" ;;
  1)
    [[ -n "$TEAM" ]] || { echo "Set AVPPLAY_DEVELOPMENT_TEAM to sign an installable development IPA." >&2; exit 1; }
    IPA="$DIST/WineVisionVR-iOS.ipa"
    ;;
  *) echo "AVPPLAY_SIGN_APP must be 0 or 1." >&2; exit 1 ;;
esac

[[ -f "$RUNTIME/AVPPLAY_SOURCE_PROVENANCE.json" ]] || { echo "Missing prepared Madeira iOS runtime overlay." >&2; exit 1; }
[[ -s "$ENTITLEMENTS" ]] || { echo "Missing iOS JIT entitlements: $ENTITLEMENTS" >&2; exit 1; }
command -v zip >/dev/null
command -v ditto >/dev/null
command -v codesign >/dev/null

AVPPLAY_ALLOW_IOS_APP_BUILD=1 \
AVPPLAY_RUNTIME_SOURCE="$RUNTIME" \
AVPPLAY_IOS_CONFIGURATION="$CONFIGURATION" \
AVPPLAY_IOS_DERIVED_DATA="$DERIVED" \
AVPPLAY_SIGN_APP="$SIGN" \
AVPPLAY_DEVELOPMENT_TEAM="$TEAM" \
bash "$ROOT/windows-vr-tools/build_ios_app.sh"

[[ -d "$APP" ]] || { echo "Xcode completed without producing $APP" >&2; exit 1; }

if [[ "$SIGN" == "1" ]]; then
  [[ -s "$APP/embedded.mobileprovision" ]] || {
    echo "Xcode did not embed a provisioning profile; this IPA is not installable on a stock iOS device." >&2
    exit 1
  }
  codesign --verify --deep --strict "$APP"
  codesign -d --entitlements :- "$APP" 2>&1 | grep -q 'com.apple.security.cs.allow-jit' || {
    echo "The signed app does not contain the allow-jit entitlement." >&2
    exit 1
  }
  codesign -d --entitlements :- "$APP" 2>&1 | grep -q 'get-task-allow' || {
    echo "The signed app does not permit development debugger attachment." >&2
    exit 1
  }
else
  echo "Packaging an unsigned development IPA. It must be signed by a sideloading tool before installation."
fi

rm -rf "$DIST/Payload"
mkdir -p "$DIST/Payload"
ditto "$APP" "$DIST/Payload/WineVision VR.app"
rm -f "$IPA"
(
  cd "$DIST"
  /usr/bin/zip -qry "$(basename "$IPA")" Payload
)
rm -rf "$DIST/Payload"
[[ -s "$IPA" ]] || { echo "IPA packaging failed." >&2; exit 1; }
unzip -tq "$IPA" >/dev/null
python3 - "$IPA" "$SIGN" <<'PY'
import pathlib, sys, zipfile
ipa = pathlib.Path(sys.argv[1])
signed = sys.argv[2] == "1"
with zipfile.ZipFile(ipa) as archive:
    names = archive.namelist()
    if not any(name.endswith(".app/Info.plist") for name in names):
        raise SystemExit("IPA does not contain an app Info.plist")
    if not any("WindowsRuntimePlugin.framework/" in name for name in names):
        raise SystemExit("IPA does not embed WindowsRuntimePlugin.framework")
    if not any("WindowsVRNativeBridge.framework/" in name for name in names):
        raise SystemExit("IPA does not embed WindowsVRNativeBridge.framework")
    if signed and not any(name.endswith(".app/embedded.mobileprovision") for name in names):
        raise SystemExit("Signed IPA does not contain its provisioning profile")
print(f"Validated {ipa.name}: {ipa.stat().st_size} bytes; signed={signed}")
PY
