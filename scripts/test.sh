#!/usr/bin/env bash
# Runs the module tests, then builds both apps.
# Usage: scripts/test.sh            (everything)
#        scripts/test.sh --unit     (module tests only)
set -euo pipefail
cd "$(dirname "$0")/.."

echo "› Module tests (Swift Testing)"
swift test --package-path Packages/MarcoKit

[[ "${1:-}" == "--unit" ]] && exit 0

DERIVED="${DERIVED_DATA:-.build/DerivedData}"
echo "› Build Marco (iOS Simulator)"
xcodebuild -project Marco.xcodeproj -scheme Marco -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath "$DERIVED" build CODE_SIGNING_ALLOWED=NO -quiet

echo "› Build Marco Authoring (macOS)"
xcodebuild -project Marco.xcodeproj -scheme MarcoAuthoring -destination 'platform=macOS' \
  -derivedDataPath "$DERIVED" build CODE_SIGNING_ALLOWED=NO -quiet
