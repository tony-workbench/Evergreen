#!/bin/sh
# Checks the films and their posters against media.sha256, that a film anywhere in docs/ is small enough for GitHub to show, and
# that each film plays from start to end.
#
#   scripts/verify-media.sh           fingerprints, then a full decode (needs ffmpeg)
#   scripts/verify-media.sh --quick   fingerprints and size only
#
# After replacing a file on purpose: shasum -a 256 <file>, and put the new line in scripts/media.sha256.
set -eu
cd "$(dirname "$0")/.."
if command -v shasum >/dev/null 2>&1; then shasum -a 256 -c scripts/media.sha256; else sha256sum -c scripts/media.sha256; fi
# GitHub's page of a file shows none of 10 MB or more.
big=$(find docs -name '*.mp4' -size +9999999c)
[ -z "$big" ] || { echo "10 MB or more, so GitHub can't show it: $big"; exit 1; }
[ "${1:-}" != "--quick" ] || exit 0
command -v ffmpeg >/dev/null 2>&1 || { echo "ffmpeg is needed to play the films through"; exit 1; }
sed -n 's/^[0-9a-f]*  \(.*\.mp4\)$/\1/p' scripts/media.sha256 | while IFS= read -r film; do
  problems=$(ffmpeg -nostdin -v error -i "$film" -f null - 2>&1)
  [ -z "$problems" ] || { echo "$film: $problems"; exit 1; }
  echo "$film: plays through"
done
