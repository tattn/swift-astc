#!/bin/bash

# Points Package.swift at the native library of a release: writes the version and the checksums of the zips that
# scripts/build-binaries.sh built, which are attached to the release under that version's tag.
#
# Usage: set-release.sh <version>

set -euo pipefail

VERSION="$1"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BINARIES="$ROOT/.build/binaries"

xcframework="$(swift package --package-path "$ROOT" compute-checksum "$BINARIES/CASTC.xcframework.zip")"
artifact_bundle="$(swift package --package-path "$ROOT" compute-checksum "$BINARIES/CASTC.artifactbundle.zip")"

VERSION="$VERSION" XCFRAMEWORK="$xcframework" ARTIFACT_BUNDLE="$artifact_bundle" perl -0pi -e '
  s/(version: )"[^"]*"/$1"$ENV{VERSION}"/;
  s/(xcframeworkChecksum: )"[^"]*"/$1"$ENV{XCFRAMEWORK}"/;
  s/(artifactBundleChecksum: )"[^"]*"/$1"$ENV{ARTIFACT_BUNDLE}"/;
' "$ROOT/Package.swift"
