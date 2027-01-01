#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if [[ "$(uname)" != Darwin ]]; then echo "Requires a Mac with Xcode 27.1 or newer."; exit 1; fi
sdk=$(xcrun --sdk iphonesimulator --show-sdk-version)
python3 -c 'import sys; assert tuple(map(int,sys.argv[1].split(".")[:2])) >= (27,1), "Select Xcode 27.1 or newer."' "$sdk"
out="$PWD/Results"
mkdir -p "$out"
work=$(mktemp -d -t WTPCapture)
trap 'rm -rf "$work"' EXIT
python3 prepare.py ../ios "$work/ios"
xcrun swiftc Check.swift -o "$work/check"
xcodebuild -quiet -project "$work/ios/WorkoutTimerPro.xcodeproj" -scheme WorkoutTimerPro -configuration Debug -destination 'generic/platform=iOS Simulator' -derivedDataPath "$work/Build" CODE_SIGNING_ALLOWED=NO build
python3 -u capture.py "$out" "$work/Build/Build/Products/Debug-iphonesimulator/WorkoutTimerPro.app" "$work/check"
