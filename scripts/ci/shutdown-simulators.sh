#!/usr/bin/env bash
# Shuts down (never deletes) the simulators ensure-simulator.sh booted for this
# runner, so finished jobs do not leave them using CPU on the shared Mac. Only
# booted devices whose name ends in "[RUNNER_NAME]" are touched.
set -euo pipefail

if [ -z "${RUNNER_NAME:-}" ]; then
  echo "RUNNER_NAME is not set, nothing to shut down." >&2
  exit 0
fi

xcrun simctl list devices booted -j \
  | python3 -c "import json,sys; [print(d['udid'], d['name']) for ds in json.load(sys.stdin)['devices'].values() for d in ds if d['state']=='Booted' and d['name'].endswith('['+sys.argv[1]+']')]" "$RUNNER_NAME" \
  | while read -r udid name; do
      echo "→ Shutting down ${name} (${udid})"
      xcrun simctl shutdown "$udid" || echo "::warning::Could not shut down ${name}."
    done
