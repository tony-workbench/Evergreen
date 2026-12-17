#!/bin/sh
# Looks inside a built Release app: no debug seeds, no launch arguments for tests, and no keys.
#   scripts/check-app-bundle.sh PATH/Evergreen.app
set -eu
app=${1:?give the .app folder}
[ -f "$app/Evergreen" ] || { echo "no app at $app"; exit 1; }
for marker in uiFakePermissions uiTrainingToday uiOfflineFor uiCalendar UITestSeed SeedCalendar; do
  if grep -r -q -a -- "$marker" "$app"; then echo "debug code in the Release build: $marker"; exit 1; fi
done
"$(dirname "$0")/scan-secrets.sh" "$app"
