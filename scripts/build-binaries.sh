#!/bin/bash

# Builds the native library (Native/) for every supported platform into .build/binaries:
# CASTC.xcframework, CASTC.artifactbundle, and a zip of each to attach to a release.
#
# Requires Xcode and the Android NDK (ANDROID_NDK_HOME).

set -euo pipefail

# The lowest API level the Swift SDK for Android supports.
ANDROID_API=28
IOS_VERSION=15.0
MACOS_VERSION=12.0

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
NATIVE="$ROOT/Native"
WORK="$ROOT/.build/native"
OUTPUT="$ROOT/.build/binaries"

if [ -z "${ANDROID_NDK_HOME:-}" ]; then
  echo "error: ANDROID_NDK_HOME is not set" >&2
  exit 1
fi
NDK_BIN="$(echo "$ANDROID_NDK_HOME"/toolchains/llvm/prebuilt/*/bin)"

# Every x86_64 target the library supports (Android's x86_64 ABI, and the Macs the macOS and iOS versions run on)
# has SSE4.2 and POPCNT.
x86_64_flags=(-msse4.2 -mpopcnt)

# Compiles Native/ for one target into a static library that exposes only the castc_ functions, so that it does not
# clash with another copy of astcenc in the same app.
# Usage: build_library <output .a> <compiler> <flags...>
build_library() {
  local output="$1" compiler="$2"
  shift 2
  local objects="$WORK/objects/$(basename "$(dirname "$output")")"
  rm -rf "$objects"
  mkdir -p "$objects" "$(dirname "$output")"
  local pids=()
  for source in "$NATIVE"/castc.cpp "$NATIVE"/astcenc/*.cpp; do
    $compiler "$@" -std=c++17 -O2 -DNDEBUG -fPIC -fvisibility=hidden -fvisibility-inlines-hidden \
      -I"$NATIVE/include" -c "$source" -o "$objects/$(basename "$source" .cpp).o" &
    pids+=($!)
  done
  for pid in "${pids[@]}"; do
    wait "$pid"
  done
  # A relocatable link turns hidden symbols into local ones on Mach-O; ELF keeps them global until localized.
  $compiler "$@" -r -nostdlib "$objects"/*.o -o "$objects/castc.o"
  if [[ "$compiler" == "$NDK_BIN"/* ]]; then
    "$NDK_BIN/llvm-objcopy" --localize-hidden "$objects/castc.o"
    rm -f "$output"
    "$NDK_BIN/llvm-ar" rcs "$output" "$objects/castc.o"
  else
    rm -f "$output"
    xcrun libtool -static -no_warning_for_no_symbols -o "$output" "$objects/castc.o"
  fi
}

# Usage: build_apple_library <name> <sdk> <triple>...
build_apple_library() {
  local name="$1" sdk="$2"
  shift 2
  local slices=()
  for triple in "$@"; do
    local flags=(-target "$triple")
    [[ "$triple" == x86_64-* ]] && flags+=("${x86_64_flags[@]}")
    build_library "$WORK/$name-$triple/libCASTC.a" "xcrun --sdk $sdk clang++" "${flags[@]}"
    slices+=("$WORK/$name-$triple/libCASTC.a")
  done
  mkdir -p "$WORK/$name"
  lipo -create "${slices[@]}" -output "$WORK/$name/libCASTC.a"
}

rm -rf "$WORK" "$OUTPUT"
mkdir -p "$OUTPUT"

build_apple_library ios iphoneos "arm64-apple-ios$IOS_VERSION"
build_apple_library ios-simulator iphonesimulator \
  "arm64-apple-ios$IOS_VERSION-simulator" "x86_64-apple-ios$IOS_VERSION-simulator"
build_apple_library macos macosx "arm64-apple-macos$MACOS_VERSION" "x86_64-apple-macos$MACOS_VERSION"

xcodebuild -create-xcframework \
  -library "$WORK/ios/libCASTC.a" -headers "$NATIVE/include" \
  -library "$WORK/ios-simulator/libCASTC.a" -headers "$NATIVE/include" \
  -library "$WORK/macos/libCASTC.a" -headers "$NATIVE/include" \
  -output "$OUTPUT/CASTC.xcframework" > /dev/null

bundle="$OUTPUT/CASTC.artifactbundle"
mkdir -p "$bundle"
cp -R "$NATIVE/include" "$bundle/include"
variants=()
for arch in aarch64 x86_64; do
  flags=(--target="$arch-linux-android$ANDROID_API")
  [ "$arch" = x86_64 ] && flags+=("${x86_64_flags[@]}")
  build_library "$bundle/android-$arch/libCASTC.a" "$NDK_BIN/clang++" "${flags[@]}"
  variants+=("$(printf '{"path": "android-%s/libCASTC.a", "supportedTriples": ["%s-unknown-linux-android"], "staticLibraryMetadata": {"headerPaths": ["include"], "moduleMapPath": "include/module.modulemap"}}' "$arch" "$arch")")
done
cat > "$bundle/info.json" <<EOF
{
  "schemaVersion": "1.0",
  "artifacts": {
    "CASTC": {
      "version": "1.0.0",
      "type": "staticLibrary",
      "variants": [
        ${variants[0]},
        ${variants[1]}
      ]
    }
  }
}
EOF

for artifact in "$OUTPUT/CASTC.xcframework" "$bundle"; do
  cp "$ROOT/LICENSE" "$artifact/LICENSE"
  cp "$NATIVE/astcenc/LICENSE.txt" "$artifact/LICENSE-astc-encoder.txt"
  (cd "$OUTPUT" && zip -qry "$(basename "$artifact").zip" "$(basename "$artifact")")
done

echo "Built into $OUTPUT"
