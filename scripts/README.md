# scripts

## Overview

Developer build and verification helpers for the Quipu Xcode project. The
directory contains one entry point, `check.sh`. It wraps `xcodebuild` for macOS
unit and UI tests, a macOS Release build, and an iOS Simulator Release build.

## Interface

- `check.sh [test|ui|release|mobile]`: positional `mode` argument; defaults to
  `test` when omitted (`check.sh:mode="${1:-test}"`).
  - `test`: runs `xcodebuild ... -scheme Quipu -destination 'platform=macOS'
    -only-testing:QuipuTests CODE_SIGNING_ALLOWED=NO test`
    (`check.sh:test)`).
  - `ui`: runs the isolated macOS interface smoke test using the `QuipuUI` scheme.
  - `release`: runs `xcodebuild ... -scheme Quipu -configuration Release
    -destination 'generic/platform=macOS' CODE_SIGNING_ALLOWED=NO build`
    (`check.sh:release)`).
  - `mobile`: runs `xcodebuild ... -scheme QuipuMobile -configuration Release
    -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build`
    (`check.sh:mobile)`).

## Invariants

- Only `test`, `ui`, `release`, and `mobile` are accepted. Any other value prints
  `Usage: scripts/check.sh [test|ui|release|mobile]` to stderr and exits with
  status `2` (`check.sh:exit 2`).
- The script fails on the first error, on unset variables, and on pipeline
  failures (`check.sh:set -euo pipefail`).
- The script always runs from the repository root, whatever the caller's working
  directory: it changes to the parent of `scripts/`
  (`check.sh:cd "$(dirname "$0")/.."`). It uses `Quipu.xcodeproj` from that root
  (`check.sh:-project Quipu.xcodeproj`).
- Code signing is disabled in every mode (`check.sh:CODE_SIGNING_ALLOWED=NO`).
- The `test` mode runs only the `QuipuTests` target
  (`check.sh:-only-testing:QuipuTests`).

## Side Effects

- Creates a private temporary DerivedData directory under `${TMPDIR:-/tmp}`,
  named `quipu-check.XXXXXX` (`check.sh:quipu_build_dir`). It passes this
  directory to `xcodebuild` (`check.sh:-derivedDataPath`), so builds do not write
  to the user's default DerivedData or the Git working tree.
- Deletes that directory when the script exits, whether it succeeds or fails
  (`check.sh:trap 'rm -rf "$quipu_build_dir"' EXIT`).
- Calls `xcodebuild`, which compiles the app and, in `test` mode, runs tests on
  the host Mac.

## Verification

- Run: `scripts/check.sh test`
