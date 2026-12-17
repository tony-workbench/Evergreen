#!/bin/sh
# Checks Evergreen in one command, with no AI key and no call to any AI.
#
#   ./verify.sh         the three engines' and the contract's tests, the
#                       home-week eval, the README's numbers against that eval,
#                       a secret scan and a word scan (needs Node.js 20+)
#   ./verify.sh --app   also builds the app and runs its unit tests on an
#                       iPhone simulator (needs Xcode; SIMULATOR='iPhone 17' by default)
#
# Prints one line per check and ends with "ALL CHECKS PASSED (N)", or exits 1.
set -u
if [ "${1:-}" = "--help" ]; then sed -n '2,11s/^# \{0,1\}//p' "$0"; exit 0; fi
cd "$(dirname "$0")" || exit 1

logs=$(mktemp -d)
trap 'rm -rf "$logs"' EXIT
passed=0
failed=0

ok() { passed=$((passed + 1)); echo "ok    $1"; }
bad() { failed=$((failed + 1)); echo "FAIL  $1"; [ -n "${2:-}" ] && [ -f "$2" ] && tail -25 "$2" | sed 's/^/      /'; }

# Runs a command quietly; on failure shows the end of its output.
run() {
  name=$1; shift
  log="$logs/$(printf '%s' "$name" | tr -c 'A-Za-z0-9' '_').log"
  if "$@" >"$log" 2>&1; then ok "$name"; else bad "$name" "$log"; fi
}

# The number after "# pass" in node --test output.
passes() { sed -n 's/^# pass \([0-9][0-9]*\)$/\1/p' "$1" | tail -1; }

# 1. Node.js
if ! command -v node >/dev/null 2>&1; then
  echo "Node.js 20 or newer is needed: https://nodejs.org"; exit 1
fi
major=$(node -p 'process.versions.node.split(".")[0]')
if [ "$major" -ge 20 ]; then ok "Node.js $major"; else bad "Node.js 20 or newer (found $major)"; fi

# 2. Engines and contract
for engine in recommend-agent memory-agent calendar-planner; do
  log="$logs/$engine.log"
  if [ ! -d "$engine/node_modules" ]; then
    (cd "$engine" && npm ci --no-audit --no-fund) >"$log" 2>&1 || { bad "$engine: npm ci" "$log"; continue; }
  fi
  if (cd "$engine" && npm test) >"$log" 2>&1; then ok "$engine: $(passes "$log") tests"; else bad "$engine tests" "$log"; fi
done
log="$logs/contract.log"
if (cd contract && npm test) >"$log" 2>&1; then ok "contract: $(passes "$log") tests"; else bad "contract tests" "$log"; fi
run "contract: the three bundles together (npm run check)" sh -c 'cd contract && npm run check'

# 3. Home-week eval, and the README's numbers against it
eval_log="$logs/eval.log"
if (cd recommend-agent && npm run eval:home) >"$eval_log" 2>&1; then
  summary=$(grep -E '^[0-9]+ of [0-9]+ weeks hold every guard' "$eval_log")
  ok "home-week eval: $summary"
else
  bad "home-week eval" "$eval_log"
fi

# The BEFORE and AFTER counts of one comparison, e.g. `section timing overTime`.
count() {
  awk -v sec="$1" -v arm="$2" -v key="$3" '
    $1 == sec && NF == 1 { inside = 1; next }
    /^$/ { inside = 0 }
    inside && index($0, arm) == 3 {
      n = split($0, parts, /[ ,]+/)
      for (i = 1; i < n; i++) if (parts[i] == key) { print parts[i + 1]; exit }
    }' "$eval_log"
}
held=$(sed -n 's/^\([0-9][0-9]*\) of \([0-9][0-9]*\) weeks hold every guard.*/\1 \2/p' "$eval_log")
weeks_held=${held% *}
weeks=${held#* }
sessions=$(count timing BEFORE sessions)
over_before=$(count timing BEFORE overTime)
over_after=$(count timing AFTER overTime)
short_before=$(count items BEFORE underFour)
short_after=$(count items AFTER underFour)
missing=""
for phrase in \
  "$weeks_held of $weeks test weeks" \
  "| $over_before of $sessions | $over_after of $sessions |" \
  "| $short_before of $sessions | $short_after of $sessions |"; do
  grep -qF -- "$phrase" README.md || missing="$missing
      README.md lacks: $phrase"
done
if [ -n "$sessions" ] && [ -z "$missing" ]; then ok "README numbers match the eval"; else bad "README numbers match the eval$missing"; fi

# 4. No secrets in tracked files
secrets=$(git ls-files -z | xargs -0 grep -I -l -E \
  'AIza[0-9A-Za-z_-]{35}|sk-[A-Za-z0-9_-]{20,}|-----BEGIN [A-Z ]*PRIVATE KEY-----|gh[pousr]_[A-Za-z0-9]{36}|xox[abprs]-[A-Za-z0-9-]{10,}|AKIA[0-9A-Z]{16}' 2>/dev/null)
if [ -z "$secrets" ]; then ok "no keys or tokens in tracked files"; else bad "keys or tokens found in: $secrets"; fi

# 5. Words: no tracked file names the event the app started at (the word is
#    split here so this file passes too); the app's own screens are checked by
#    UserFacingWordsTests (no "demo", "scenario", Amplitude or checkout).
event=hack; event=${event}athon
words=$(git ls-files -z | xargs -0 grep -I -l -i "$event" 2>/dev/null)
if [ -z "$words" ]; then ok "word scan"; else bad "\"$event\" found in: $words"; fi

# 6. The app (optional)
if [ "${1:-}" = "--app" ]; then
  sim=${SIMULATOR:-iPhone 17}
  run "app: build and unit tests on $sim" xcodebuild test \
    -project app/Evergreen.xcodeproj -scheme Evergreen \
    -destination "platform=iOS Simulator,name=$sim" \
    -only-testing:EvergreenTests CODE_SIGNING_ALLOWED=NO
fi

echo
if [ "$failed" -eq 0 ]; then
  echo "ALL CHECKS PASSED ($passed)"
else
  echo "$failed FAILED, $passed passed"
  exit 1
fi
