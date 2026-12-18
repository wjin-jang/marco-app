#!/usr/bin/env bash
# Lints all Swift code: swift-format (layout) then SwiftLint (correctness and smells).
# Usage: scripts/lint.sh
set -euo pipefail
cd "$(dirname "$0")/.."

echo "› swift-format"
swift format lint --strict --parallel --recursive App Packages/MarcoKit/Sources Packages/MarcoKit/Tests \
  Packages/MarcoKit/Package.swift BuildTools/Package.swift

echo "› SwiftLint"
swift package --package-path BuildTools resolve >/dev/null
SWIFTLINT="$(find BuildTools/.build/artifacts -path '*macos/swiftlint' -type f | head -n 1)"
if [[ -z "$SWIFTLINT" ]]; then
  echo "SwiftLint binary not found after resolving BuildTools" >&2
  exit 1
fi
"$SWIFTLINT" lint --strict --quiet
