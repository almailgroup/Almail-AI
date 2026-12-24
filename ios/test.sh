#!/bin/bash
# Runs tests on the simulator in $DESTINATION.
#   test.sh <name for the results> <UnitTests, UITests or one test>
set -eo pipefail
cd "$(dirname "$0")"
mkdir -p screenshots
# Keeps the pictures even when a test fails.
trap 'xcrun xcresulttool export attachments --path "build/$1.xcresult" --output-path "screenshots/$1" > /dev/null' EXIT
xcodebuild test-without-building -project AlmailAI.xcodeproj -scheme AlmailAI -destination "$DESTINATION" \
  -derivedDataPath build -only-testing "$2" -resultBundlePath "build/$1.xcresult" \
  -parallel-testing-enabled NO -test-timeouts-enabled YES -maximum-test-execution-time-allowance 420 \
  | tee "$1.log" | xcbeautify --renderer github-actions
