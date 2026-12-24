#!/bin/bash
# Makes AlmailAI.xcodeproj from project.yml, with a fixed version of XcodeGen.
set -eo pipefail
cd "$(dirname "$0")"
version=2.49.1
tools=build/xcodegen-$version
if [ ! -d "$tools" ]; then
  mkdir -p build
  curl -fsSL --retry 3 -o build/xcodegen.zip "https://github.com/yonaskolb/XcodeGen/releases/download/$version/xcodegen.zip"
  shasum -a 256 build/xcodegen.zip
  unzip -q build/xcodegen.zip -d "$tools"
fi
"$tools/xcodegen/bin/xcodegen" generate
