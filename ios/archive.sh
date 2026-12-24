#!/bin/bash
# Builds the app the way the App Store gets it, without signing it yet.
# Signing happens on the way out, so no certificate has to exist beforehand.
#   archive.sh <build number> [team ID]
set -eo pipefail
cd "$(dirname "$0")"
xcodebuild archive -project AlmailAI.xcodeproj -scheme AlmailAI -destination "generic/platform=iOS" \
  -archivePath build/AlmailAI.xcarchive -derivedDataPath build/archive \
  CODE_SIGNING_ALLOWED=NO CURRENT_PROJECT_VERSION="$1" DEVELOPMENT_TEAM="$2" \
  | tee archive.log | xcbeautify --renderer github-actions
