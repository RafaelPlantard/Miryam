#!/usr/bin/env bash
# Ensures this runner has its own simulator for the given platform, creating it
# when missing, boots it and exports its UDID. The OS version and device type
# come from simulators.conf.
#
# CI pins simulator OS versions because snapshot baselines are recorded on a
# specific OS, and Xcode updates add newer runtimes whose device lists differ.
# Several self-hosted runners share one Mac, so each runner gets a private
# device (named after RUNNER_NAME): jobs on different runners installing the
# same app on one shared simulator kill each other's test runs.
#
# Usage: ensure-simulator.sh <iOS|watchOS|tvOS|visionOS> [env-var]
#   e.g. ensure-simulator.sh tvOS TVOS_SIMULATOR_ID
# Prints the UDID to stdout (everything else goes to stderr) and, on GitHub
# Actions, writes <env-var>=<udid> to GITHUB_ENV when a name is given.
set -euo pipefail

if [ "$#" -lt 1 ] || [ "$#" -gt 2 ]; then
  echo "Usage: $0 <iOS|watchOS|tvOS|visionOS> [env-var]" >&2
  exit 1
fi

platform="$1"
env_var="${2:-}"
config="$(dirname "$0")/simulators.conf"

version=""
device_type_name=""
while read -r name os device; do
  if [ "$name" = "$platform" ]; then
    version="$os"
    device_type_name="$device"
  fi
done < "$config"

if [ -z "$version" ] || [ -z "$device_type_name" ]; then
  echo "::error::No simulator configured for '${platform}' in ${config}." >&2
  exit 1
fi

# CoreSimulator identifies visionOS runtimes as xrOS.
runtime_platform="${platform/visionOS/xrOS}"
runtime_id="com.apple.CoreSimulator.SimRuntime.${runtime_platform}-${version//./-}"

if [ -n "${RUNNER_NAME:-}" ]; then
  device_name="${device_type_name} [${RUNNER_NAME}]"
else
  device_name="$device_type_name"
fi

if ! xcrun simctl list runtimes -j \
  | python3 -c "import json,sys; ids=[r['identifier'] for r in json.load(sys.stdin)['runtimes'] if r.get('isAvailable')]; sys.exit(0 if sys.argv[1] in ids else 1)" "$runtime_id"; then
  echo "::error::Simulator runtime ${platform} ${version} (${runtime_id}) is not installed on this runner. Install it with: xcodebuild -downloadPlatform ${platform} -buildVersion ${version}" >&2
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
    echo "::error::Unknown simulator device type '${device_type_name}'." >&2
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

if [ -n "$env_var" ] && [ -n "${GITHUB_ENV:-}" ]; then
  echo "${env_var}=${udid}" >> "$GITHUB_ENV"
fi
echo "$udid"
