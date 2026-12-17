#!/usr/bin/env bash
# Ensures a simulator with the given device type exists for the given runtime,
# creating it when missing. CI pins simulator OS versions because snapshot
# baselines are recorded on a specific OS; Xcode updates add newer runtimes
# whose device lists differ (e.g. iOS 27 ships no "iPhone 17 Pro Max").
#
# Usage: ensure-simulator.sh <platform> <os-version> <device-type-name>
#   e.g. ensure-simulator.sh tvOS 26.5 "Apple TV 4K (3rd generation)"
set -euo pipefail

if [ "$#" -ne 3 ]; then
  echo "Usage: $0 <platform> <os-version> <device-type-name>"
  exit 1
fi

platform="$1"
version="$2"
device_name="$3"
runtime_id="com.apple.CoreSimulator.SimRuntime.${platform}-${version//./-}"

if ! xcrun simctl list runtimes -j \
  | python3 -c "import json,sys; ids=[r['identifier'] for r in json.load(sys.stdin)['runtimes'] if r.get('isAvailable')]; sys.exit(0 if sys.argv[1] in ids else 1)" "$runtime_id"; then
  echo "::error::Simulator runtime ${platform} ${version} (${runtime_id}) is not installed on this runner. Install it with: xcodebuild -downloadPlatform ${platform} -buildVersion ${version}"
  exit 1
fi

if xcrun simctl list devices -j available \
  | python3 -c "import json,sys; devs=json.load(sys.stdin)['devices'].get(sys.argv[1], []); sys.exit(0 if any(d['name']==sys.argv[2] for d in devs) else 1)" "$runtime_id" "$device_name"; then
  echo "✓ ${device_name} (${platform} ${version}) available"
  exit 0
fi

device_type_id=$(xcrun simctl list devicetypes -j \
  | python3 -c "import json,sys; m=[t['identifier'] for t in json.load(sys.stdin)['devicetypes'] if t['name']==sys.argv[1]]; print(m[0] if m else '')" "$device_name")

if [ -z "$device_type_id" ]; then
  echo "::error::Unknown simulator device type '${device_name}'."
  exit 1
fi

echo "→ Creating ${device_name} on ${platform} ${version}..."
xcrun simctl create "$device_name" "$device_type_id" "$runtime_id"
