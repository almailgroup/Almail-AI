#!/bin/bash
# Runs one set of tests on the simulator in $DESTINATION.
#   test.sh UnitTests|UITests
set -eo pipefail
cd "$(dirname "$0")"
xcodebuild test-without-building -project AlmailAI.xcodeproj -scheme AlmailAI -destination "$DESTINATION" \
  -derivedDataPath build -only-testing "$1" -resultBundlePath "build/$1.xcresult" \
  -parallel-testing-enabled NO -test-timeouts-enabled YES -maximum-test-execution-time-allowance 180 \
  | tee "$1.log" | xcbeautify --renderer github-actions
