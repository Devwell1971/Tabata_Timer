#!/bin/bash
# Local, unsigned test build. No upload, account changes or simulator reset.
set -euo pipefail
cd "$(dirname "$0")/.."
if ! command -v xcodebuild >/dev/null; then
    echo "Requires macOS with Xcode 27.1 or newer." >&2
    exit 1
fi
xcodebuild -version
sdk="$(xcrun --sdk iphonesimulator --show-sdk-version)"
python3 - "$sdk" <<'PY'
import sys
if tuple(map(int, sys.argv[1].split('.')[:2])) < (27, 1):
    sys.exit("Select Xcode 27.1 or later to include iPhone Duo fold support.")
PY
work=$(mktemp -d -t WorkoutTimerChecks)
trap 'rm -rf "$work"' EXIT
python3 Tests/check_release.py
xcrun swiftc Shared/Engine.swift Tests/main.swift -o "$work/engine"
"$work/engine"
xcodebuild -project WorkoutTimerPro.xcodeproj -scheme WorkoutTimerPro \
    -configuration Release -destination 'generic/platform=iOS Simulator' \
    -derivedDataPath "$work/build" CODE_SIGNING_ALLOWED=NO build
python3 - "$work/build/Build/Products/Release-iphonesimulator/WorkoutTimerPro.app" <<'PY'
from pathlib import Path
import plistlib, sys
app = Path(sys.argv[1])
for path, suffix in [(app, ''), (app / 'PlugIns/WorkoutLive.appex', '.live')]:
    info = plistlib.loads((path / 'Info.plist').read_bytes())
    assert info["CFBundleIdentifier"] == 'net.flyingmile.workouttimerpro' + suffix
    assert info["CFBundleShortVersionString"] == '1.04'
    assert info["CFBundleVersion"] == '12'
    assert sorted(info["UIDeviceFamily"]) == [1, 2]
    print(path.name, '1.04 (12) iPhone + iPad')
PY
xcrun swiftc Shared/Engine.swift Watch/WatchState.swift Tests/WatchChecks.swift -o "$work/watch-check"
"$work/watch-check"
xcodebuild -project WorkoutTimerPro.xcodeproj -scheme WorkoutTimerWatch -configuration Release -destination 'generic/platform=watchOS Simulator' -derivedDataPath "$work/watch" CODE_SIGNING_ALLOWED=NO build
echo 'Unsigned checks complete. Verify the device layouts before archiving.'
