#!/bin/bash
# Opt-in source build recipe for the pinned iOS device runtime.
# The caller must explicitly opt in; do not run it for static inspection.
set -euo pipefail
if [[ "${AVPPLAY_ALLOW_RUNTIME_BUILD:-0}" != "1" ]]; then
    echo "Runtime build requires explicit opt-in: set AVPPLAY_ALLOW_RUNTIME_BUILD=1." >&2
    exit 1
fi
task_root="$(cd "$(dirname "$0")/.." && pwd)"
runtime_root="${AVPPLAY_RUNTIME_SOURCE:-$task_root/runtime-source-ios}"
if [[ "${AVPPLAY_ENABLE_D3D12:-0}" == "1" ]]; then
    echo "The current iOS host profile is D3D11-only; the experimental D3D12 profile is not enabled for iOS." >&2
    exit 1
fi
export AVPPLAY_RUNTIME_SOURCE="$runtime_root"
if [[ ! -d "$runtime_root" ]]; then
    echo "Prepare the pinned runtime source overlay first." >&2
    exit 1
fi
if ! xcrun --sdk iphoneos --show-sdk-path >/dev/null 2>&1; then
    echo "The selected Xcode does not provide an iphoneos SDK; install/select full Xcode before building the iOS device runtime." >&2
    exit 1
fi
if [[ ! -d "$runtime_root/toolchains/llvm-project/llvm" ]]; then
    echo "Missing LLVM source at runtime-source-ios/toolchains/llvm-project/llvm; fetch/build the external LLVM dependency first." >&2
    exit 1
fi
if [[ ! -d "$runtime_root/toolchains/llvm-ios-build/include" || ! -d "$runtime_root/toolchains/llvm-ios-build/lib" ]]; then
    echo "Missing LLVM headers/libraries at runtime-source-ios/toolchains/llvm-ios-build; provide a iOS device-targeted LLVM build before compiling FEX or DXMT." >&2
    exit 1
fi
shopt -s nullglob
llvm_archives=("$runtime_root/toolchains/llvm-ios-build/lib/"*.a)
if (( ${#llvm_archives[@]} == 0 )); then
    echo "No LLVM static archives found under runtime-source-ios/toolchains/llvm-ios-build/lib." >&2
    exit 1
fi
# Reuse Madeira's audited iOS-device archives when they are present in the
# pinned source tree. Build only missing outputs; never relabel macOS/xros libs.
gnutls_archives=(
    "$runtime_root/app/Madeira/libgmp.a"
    "$runtime_root/app/Madeira/libgnutls.a"
    "$runtime_root/app/Madeira/libhogweed.a"
    "$runtime_root/app/Madeira/libnettle.a"
)
have_gnutls=1
for archive in "${gnutls_archives[@]}"; do
    [[ -s "$archive" ]] || have_gnutls=0
done
# The three Wine crypto unixlibs include GnuTLS/Nettle/GMP headers. Madeira's
# tracked .a files alone are not a complete development prefix. Reuse the
# archives only when the matching iOS headers are also present; otherwise
# materialize the pinned toolchain prefix from Madeira's checked-in sources.
for header in \
    "$runtime_root/toolchains/gnutls-ios/include/gnutls/gnutls.h" \
    "$runtime_root/toolchains/gnutls-ios/include/nettle/nettle.h" \
    "$runtime_root/toolchains/gnutls-ios/include/nettle/hmac.h" \
    "$runtime_root/toolchains/gnutls-ios/include/gmp.h"; do
    [[ -s "$header" ]] || have_gnutls=0
done
if (( have_gnutls )); then
    echo "Reusing complete Madeira iOS GnuTLS development prefix (archives + headers)."
else
    echo "Pinned archives exist, but the GnuTLS development headers/prefix are incomplete; building the pinned prefix."
    bash "$runtime_root/build/gnutls-ios/build.sh"
fi
bash "$runtime_root/build/ffmpeg/build.sh"
bash "$runtime_root/build/fex-ios/build.sh"
# The prepared source overlay intentionally excludes generated Wine build
# directories and every cached archive. Recreate the host headers/code
# generators before compiling the iphoneos native ntdll/wineserver/win32u sources.
bash "$task_root/windows-vr-tools/prepare_wine_native.sh"
# Wine's dwrite and win32u Unix archives compile the pinned FreeType source
# into the iphoneos application. Madeira's build script expects research/freetype
# inside the prepared profile, so provide a verified symlink to the external
# source checkout rather than copying or relabeling a macOS/Homebrew archive.
freetype_source="${AVPPLAY_FREETYPE_SOURCE:-$task_root/third-party/freetype}"
if [[ ! -d "$freetype_source/.git" ]]; then
    echo "Missing pinned FreeType source checkout: $freetype_source (set AVPPLAY_FREETYPE_SOURCE)." >&2
    exit 1
fi
expected_freetype_revision="$(python3 - "$task_root/windows-vr-tools/sources.lock.json" <<'PY'
import json, pathlib, sys
lock = json.loads(pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))
print(next(item["revision"] for item in lock["sources"] if item["name"] == "freetype"))
PY
)"
actual_freetype_revision="$(git -C "$freetype_source" rev-parse HEAD)"
if [[ "$actual_freetype_revision" != "$expected_freetype_revision" ]]; then
    echo "FreeType checkout revision mismatch: expected $expected_freetype_revision, got $actual_freetype_revision." >&2
    exit 1
fi
freetype_link="$runtime_root/research/freetype"
mkdir -p "$(dirname "$freetype_link")"
if [[ -e "$freetype_link" || -L "$freetype_link" ]]; then
    source_real="$(cd "$freetype_source" && pwd -P)"
    if [[ ! -d "$freetype_link" ]]; then
        echo "Refusing invalid profile FreeType path: $freetype_link" >&2
        exit 1
    fi
    link_real="$(cd "$freetype_link" && pwd -P)"
    if [[ "$source_real" != "$link_real" ]]; then
        echo "Refusing unexpected profile FreeType path: $freetype_link" >&2
        exit 1
    fi
else
    ln -s "$freetype_source" "$freetype_link"
fi
bash "$runtime_root/build/freetype-ios/build.sh"
bash "$runtime_root/build/ntdll-unix/build.sh"
bash "$runtime_root/build/wineserver/build.sh"
# The upstream script merges FreeType into this output. Starting with its
# previous merged archive retains duplicate FreeType members on repeat builds.
rm -f "$runtime_root/build/win32u-unix/obj/libwin32u_unix.a"
bash "$runtime_root/build/win32u-unix/build.sh"
if [[ "${AVPPLAY_ENABLE_D3D12:-0}" != "1" ]]; then
# Madeira also tracks its iOS-device DXMT archive in the pinned source tree.
# Reuse it as the baseline and build DXMT only if that exact archive is absent.
mkdir -p "$runtime_root/build/dxmt-ios"
if [[ -s "$runtime_root/app/libdxmt_unix.a" && ! -s "$runtime_root/build/dxmt-ios/libdxmt_unix.a" ]]; then
    cp "$runtime_root/app/libdxmt_unix.a" "$runtime_root/build/dxmt-ios/libdxmt_unix.a"
fi
if [[ ! -s "$runtime_root/build/dxmt-ios/libdxmt_unix.a" ]]; then
    bash "$runtime_root/build/dxmt-ios/build.sh"
fi
xcrun --sdk iphoneos libtool -static -o "$runtime_root/app/Madeira/libdxmt_combined.a" \
    "$runtime_root/build/dxmt-ios/libdxmt_unix.a" "${llvm_archives[@]}"
fi
# Only replace the tracked archives when a local rebuild actually ran.
# Otherwise retain the verified prebuilt iOS-device copies from Madeira.
if [[ -s "$runtime_root/toolchains/gnutls-ios/lib/libgnutls.a" ]]; then
    cp "$runtime_root/toolchains/gnutls-ios/lib/libgnutls.a" "$runtime_root/app/Madeira/libgnutls.a"
    cp "$runtime_root/toolchains/gnutls-ios/lib/libhogweed.a" "$runtime_root/app/Madeira/libhogweed.a"
    cp "$runtime_root/toolchains/gnutls-ios/lib/libnettle.a" "$runtime_root/app/Madeira/libnettle.a"
    cp "$runtime_root/toolchains/gnutls-ios/lib/libgmp.a" "$runtime_root/app/Madeira/libgmp.a"
fi
if [[ "${AVPPLAY_ENABLE_D3D12:-0}" != "1" ]]; then
    python3 "$task_root/windows-vr-tools/resource_receipt.py" native --runtime-source "$runtime_root"
fi
# The modern native receipt is recorded after its same-source graphics archive
# and guest DLLs have actually completed in build_wine_guest_resources.sh.
# PE-side Wine/DXMT/OpenXR/OpenComposite compilation and resources are separate
# Windows target build recipes. No native platform marker rewriting is used.
