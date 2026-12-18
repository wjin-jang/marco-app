#!/usr/bin/env bash
# Rewrites Swift files in place with swift-format, then applies SwiftLint autocorrections.
set -euo pipefail
cd "$(dirname "$0")/.."

swift format format --in-place --parallel --recursive App Packages/MarcoKit/Sources Packages/MarcoKit/Tests \
  Packages/MarcoKit/Package.swift BuildTools/Package.swift

swift package --package-path BuildTools resolve >/dev/null
SWIFTLINT="$(find BuildTools/.build/artifacts -path '*macos/swiftlint' -type f | head -n 1)"
"$SWIFTLINT" lint --fix --quiet
