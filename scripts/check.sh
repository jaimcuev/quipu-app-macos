#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
mode="${1:-test}"
case "$mode" in
  test|ui|release|mobile) ;;
  *) echo "Usage: scripts/check.sh [test|ui|release|mobile]" >&2; exit 2 ;;
esac

# A private temporary directory avoids user DerivedData and keeps builds out of Git.
quipu_build_dir=$(mktemp -d "${TMPDIR:-/tmp}/quipu-check.XXXXXX")
trap 'rm -rf "$quipu_build_dir"' EXIT

case "$mode" in
  test)
    xcodebuild -project Quipu.xcodeproj -scheme Quipu \
      -destination 'platform=macOS' -derivedDataPath "$quipu_build_dir" \
      -only-testing:QuipuTests CODE_SIGNING_ALLOWED=NO test
    ;;
  ui)
    xcodebuild -project Quipu.xcodeproj -scheme QuipuUI \
      -destination 'platform=macOS' -derivedDataPath "$quipu_build_dir" \
      CODE_SIGNING_ALLOWED=NO test
    ;;
  release)
    xcodebuild -project Quipu.xcodeproj -scheme Quipu -configuration Release \
      -destination 'generic/platform=macOS' -derivedDataPath "$quipu_build_dir" \
      CODE_SIGNING_ALLOWED=NO build
    ;;
  mobile)
    xcodebuild -project Quipu.xcodeproj -scheme QuipuMobile -configuration Release \
      -destination 'generic/platform=iOS Simulator' -derivedDataPath "$quipu_build_dir" \
      CODE_SIGNING_ALLOWED=NO build
    ;;
esac
