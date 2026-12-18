#!/usr/bin/env bash
# Ensures this runner has its own simulator of the given device type on the
# given runtime, creating it when missing, and exports its UDID.
#
# CI pins simulator OS versions because snapshot baselines are recorded on a
# specific OS; Xcode updates add newer runtimes whose device lists differ
# (e.g. iOS 27 ships no "iPhone 17 Pro Max"). Several self-hosted runners share
# one Mac, so each runner gets a private device (named after RUNNER_NAME):
# jobs on different runners installing the same app on one shared simulator
# kill each other's test runs.
#
# Usage: ensure-simulator.sh <platform> <os-version> <device-type-name> <env-var>
#   e.g. ensure-simulator.sh tvOS 26.5 "Apple TV 4K (3rd generation)" TVOS_SIMULATOR_ID
# Prints the UDID and, on GitHub Actions, writes <env-var>=<udid> to GITHUB_ENV.
set -euo pipefail

if [ "$#" -ne 4 ]; then
  echo "Usage: $0 <platform> <os-version> <device-type-name> <env-var>"
  exit 1
fi

platform="$1"
version="$2"
device_type_name="$3"
env_var="$4"
runtime_id="com.apple.CoreSimulator.SimRuntime.${platform}-${version//./-}"

if [ -n "${RUNNER_NAME:-}" ]; then
  device_name="${device_type_name} [${RUNNER_NAME}]"
else
  device_name="$device_type_name"
fi

if ! xcrun simctl list runtimes -j \
  | python3 -c "import json,sys; ids=[r['identifier'] for r in json.load(sys.stdin)['runtimes'] if r.get('isAvailable')]; sys.exit(0 if sys.argv[1] in ids else 1)" "$runtime_id"; then
  echo "::error::Simulator runtime ${platform} ${version} (${runtime_id}) is not installed on this runner. Install it with: xcodebuild -downloadPlatform ${platform} -buildVersion ${version}"
  exit 1
fi

udid=$(xcrun simctl list devices -j available \
  | python3 -c "import json,sys; devs=json.load(sys.stdin)['devices'].get(sys.argv[1], []); m=[d['udid'] for d in devs if d['name']==sys.argv[2]]; print(m[0] if m else '')" "$runtime_id" "$device_name")

if [ -n "$udid" ]; then
  echo "✓ ${device_name} (${platform} ${version}) available: ${udid}" >&2
else
  device_type_id=$(xcrun simctl list devicetypes -j \
    | python3 -c "import json,sys; m=[t['identifier'] for t in json.load(sys.stdin)['devicetypes'] if t['name']==sys.argv[1]]; print(m[0] if m else '')" "$device_type_name")

  if [ -z "$device_type_id" ]; then
    echo "::error::Unknown simulator device type '${device_type_name}'."
    exit 1
  fi

  echo "→ Creating ${device_name} on ${platform} ${version}..." >&2
  udid=$(xcrun simctl create "$device_name" "$device_type_id" "$runtime_id")
fi

# Boot now and wait until the device is fully up: a device that xcodebuild
# boots on demand can refuse the first launch with 'Busy ("Application failed
# preflight checks")' while SpringBoard is still starting.
echo "→ Booting ${device_name}..." >&2
xcrun simctl bootstatus "$udid" -b >&2

if [ -n "${GITHUB_ENV:-}" ]; then
  echo "${env_var}=${udid}" >> "$GITHUB_ENV"
fi
echo "$udid"
