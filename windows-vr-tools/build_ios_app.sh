#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd -P)"
if [[ "${AVPPLAY_ALLOW_IOS_APP_BUILD:-0}" != "1" ]]; then
    echo "Set AVPPLAY_ALLOW_IOS_APP_BUILD=1 to opt into the iOS Xcode build." >&2
    exit 1
fi
RUNTIME="${AVPPLAY_RUNTIME_SOURCE:-$ROOT/runtime-source-ios}"
case "$RUNTIME" in /*) ;; *) echo "AVPPLAY_RUNTIME_SOURCE must be an absolute path." >&2; exit 1 ;; esac
[[ -f "$RUNTIME/AVPPLAY_SOURCE_PROVENANCE.json" ]] || { echo "Missing iOS source provenance." >&2; exit 1; }
python3 - "$RUNTIME/AVPPLAY_SOURCE_PROVENANCE.json" <<'PY'
import json, pathlib, sys
p=json.loads(pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))
if p.get("targetPlatform") != "iOS":
    raise SystemExit("The selected runtime overlay is not an iOS device profile.")
PY
for archive in libntdll_unix.a libwineserver.a libwin32u_unix.a libdxmt_combined.a libgnutls.a libhogweed.a libnettle.a libgmp.a libavformat.a libavcodec.a libswresample.a libavutil.a; do
    [[ -s "$RUNTIME/app/Madeira/$archive" ]] || { echo "Missing iOS native archive: $RUNTIME/app/Madeira/$archive" >&2; exit 1; }
done
for pair in \
    "FEX/build-ios/FEXCore/Source/libFEXCore.a" \
    "FEX/build-ios/FEXCore/Source/libFEXCore_Base.a" \
    "FEX/build-ios/FEXCore/Source/libJemallocLibs.a" \
    "FEX/build-ios/External/fmt/libfmt.a" \
    "FEX/build-ios/External/cephes/libcephes_128bit.a" \
    "FEX/build-ios/External/xxhash/cmake_unofficial/libxxhash.a" \
    "FEX/build-ios/External/SoftFloat-3e/libsoftfloat_3e.a"; do
    [[ -s "$RUNTIME/$pair" ]] || { echo "Missing iOS FEX archive: $RUNTIME/$pair" >&2; exit 1; }
done
for resource in "$ROOT/visionos-windows-vr/Resources/Runtime/nls" "$ROOT/visionos-windows-vr/Resources/WindowsVR" "$ROOT/visionos-windows-vr/Resources/VRSmoke"; do
    [[ -d "$resource" ]] || { echo "Missing staged app resource directory: $resource" >&2; exit 1; }
done
export AVPPLAY_RUNTIME_SOURCE="$RUNTIME"
export AVPPLAY_DXMT_LINK_FLAG="${AVPPLAY_DXMT_LINK_FLAG:--ldxmt_combined}"
cd "$ROOT/ios-vr-host"
command -v xcodegen >/dev/null 2>&1 || { echo "Install XcodeGen first." >&2; exit 1; }
command -v xcodebuild >/dev/null 2>&1 || { echo "Select full Xcode first." >&2; exit 1; }
xcodegen generate
configuration="${AVPPLAY_IOS_CONFIGURATION:-Debug}"
derived="${AVPPLAY_IOS_DERIVED_DATA:-$ROOT/.build-ios-vr}"
sign="${AVPPLAY_SIGN_APP:-0}"
args=(-project WineVisionVRiOS.xcodeproj -scheme WineVisionVRiOS -configuration "$configuration" -destination "generic/platform=iOS" -derivedDataPath "$derived")
if [[ "$sign" == "1" ]]; then
    [[ -n "${AVPPLAY_DEVELOPMENT_TEAM:-}" ]] || { echo "Set AVPPLAY_DEVELOPMENT_TEAM to sign the app." >&2; exit 1; }
    args+=( -allowProvisioningUpdates "DEVELOPMENT_TEAM=$AVPPLAY_DEVELOPMENT_TEAM" "CODE_SIGN_STYLE=Automatic" )
else
    args+=( "CODE_SIGNING_ALLOWED=NO" )
fi
xcodebuild "${args[@]}" build
