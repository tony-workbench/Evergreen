#!/bin/sh
# Prints the last two minutes of the app's own log from the simulator that is running, and keeps a copy in .local/.
#   scripts/app-log.sh [MINUTES]
set -eu
cd "$(dirname "$0")/.."
minutes=${1:-2}
mkdir -p .local
out=".local/app-log-$(date +%Y%m%d-%H%M%S).txt"
xcrun simctl spawn booted log show --last "${minutes}m" --style compact --info \
  --predicate 'subsystem == "com.evergreentraining.app"' | tee "$out"
echo "Saved in $out" >&2
