#!/usr/bin/env bash
# Run only against an iOS Simulator. Restore already existing RunnerTests intact.
set -euo pipefail
cd "$(dirname "$0")/../.."
sim="${1:?Pass an iOS simulator UDID, not a physical device}"
swift=ios/RunnerTests/RunnerTests.swift
[[ -f "$swift" ]] || { echo "Generate the iOS Runner first." >&2; exit 1; }
saved=$(mktemp); cp "$swift" "$saved"
trap 'cp "$saved" "$swift"; rm -f "$saved"' EXIT
cat packages/meshup_ios_session/ios/meshup_ios_session/Sources/meshup_ios_session/SessionVault.swift \
    tool/ios_native_tests/RunnerTests.swift "$saved" > "$swift"
xcodebuild -workspace ios/Runner.xcworkspace -scheme Runner \
  -configuration Debug -destination "platform=iOS Simulator,id=$sim" \
  -only-testing:RunnerTests -parallel-testing-enabled NO test
