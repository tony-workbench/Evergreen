#!/bin/sh
# Checks Evergreen in one command, with no AI key and no call to any AI.
#
#   ./verify.sh         the engines' and the contract's tests, the copies of the
#                       engine bundles, the home-week eval, the README's numbers
#                       against it, lint, format, types, the live demo in a
#                       headless browser, design tokens, media fingerprints and
#                       a secret scan (needs Node.js 20+; uv for the Python
#                       scripts and the demo)
#   ./verify.sh --app   also builds the app and runs its unit tests on an iPhone
#                       simulator, then builds the Release app and looks inside it
#                       (needs Xcode; SIMULATOR='iPhone 17' by default)
#   ./verify.sh --app-only   just that last part
#
# Prints one line per check, says what it did not check, and ends with
# "ALL CHECKS PASSED (N)", or exits 1.
set -u
usage() { sed -n '2,17s/^# \{0,1\}//p' "$0"; }
app=no
for argument in "$@"; do
  case "$argument" in
    --help) usage; exit 0 ;;
    --app) app=yes ;;
    --app-only) app=only ;;
    *) echo "Unknown option: $argument" >&2; usage >&2; exit 2 ;;
  esac
done
cd "$(dirname "$0")" || exit 1

logs=$(mktemp -d)
trap 'rm -rf "$logs"' EXIT
passed=0
failed=0
skipped=""

# Something that was not checked, and why. On CI nothing may be left out.
skip() { if [ -n "${CI:-}" ]; then bad "$1: $2"; else skipped="$skipped
      $1: $2"; fi; }
ok() { passed=$((passed + 1)); echo "ok    $1"; }
bad() { failed=$((failed + 1)); echo "FAIL  $1"; [ -n "${2:-}" ] && [ -f "$2" ] && { grep -E '✘.*recorded an issue' "$2" | head -20; tail -25 "$2"; } | sed 's/^/      /'; }

# Runs a command quietly; on failure shows the end of its output.
run() {
  name=$1; shift
  log="$logs/$(printf '%s' "$name" | tr -c 'A-Za-z0-9' '_').log"
  if "$@" >"$log" 2>&1; then ok "$name"; else bad "$name" "$log"; fi
}

# The number of passed tests in node --test output: "# pass 12", or "ℹ pass 12" where Node picks its other report.
passes() { sed -n 's/^[^ ]* pass \([0-9][0-9]*\)$/\1/p' "$1" | tail -1; }

# Reports a test run, which must have passed with at least one test.
tests() {
  count=$(passes "$2")
  if [ "${count:-0}" -gt 0 ]; then ok "$1: $count tests"; else bad "$1: no passing test was counted" "$2"; fi
}

if [ "$app" != only ]; then
# 1. Node.js
if ! command -v node >/dev/null 2>&1; then
  echo "Node.js 20 or newer is needed: https://nodejs.org"; exit 1
fi
major=$(node -p 'process.versions.node.split(".")[0]')
if [ "$major" -ge 20 ]; then ok "Node.js $major"; else bad "Node.js 20 or newer (found $major)"; fi

# 2. Engines and contract. A missing bundle or package fails instead of skipping.
export EVERGREEN_STRICT=1
for engine in recommend-agent memory-agent calendar-planner; do
  log="$logs/$engine.log"
  if [ ! -d "$engine/node_modules" ]; then
    (cd "$engine" && npm ci --ignore-scripts --no-audit --no-fund) >"$log" 2>&1 || { bad "$engine: npm ci" "$log"; continue; }
  fi
  if (cd "$engine" && npm test) >"$log" 2>&1; then tests "$engine" "$log"; else bad "$engine tests" "$log"; fi
done
log="$logs/contract.log"
if (cd contract && npm test) >"$log" 2>&1; then tests contract "$log"; else bad "contract tests" "$log"; fi
run "contract: the three bundles together (npm run check)" sh -c 'cd contract && npm run check'

# The app and the live demo ship copies of the three bundles; each must be the engine's own build.
stale=""
for pair in \
  "memory-agent/dist/memory-phone.js app/Evergreen/Resources/Memory/memory-phone.js" \
  "recommend-agent/dist/recommend-phone.js app/Evergreen/Resources/Engines/recommend-phone.js" \
  "calendar-planner/dist/calendar-phone.js app/Evergreen/Resources/Engines/calendar-phone.js" \
  "memory-agent/dist/memory-phone.js docs/demo/engines/memory-phone.js" \
  "recommend-agent/dist/recommend-phone.js docs/demo/engines/recommend-phone.js" \
  "calendar-planner/dist/calendar-phone.js docs/demo/engines/calendar-phone.js"; do
  # shellcheck disable=SC2086
  cmp -s $pair || stale="$stale ${pair#* }"
done
if [ -z "$stale" ]; then ok "the engine bundles in the app and the demo match dist"; else bad "copy dist over:$stale"; fi

# 3. Home-week eval, and the README's numbers against it
eval_log="$logs/eval.log"
if (cd recommend-agent && npm run eval:home) >"$eval_log" 2>&1; then
  summary=$(grep -E '^[0-9]+ of [0-9]+ weeks hold every guard' "$eval_log")
  if [ -n "$summary" ]; then ok "home-week eval: $summary"; else bad "home-week eval: no summary line in its output" "$eval_log"; fi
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
  "| Runs past the time you have | $over_before of $sessions | $over_after of $sessions |" \
  "| Has fewer than four movements | $short_before of $sessions | $short_after of $sessions |"; do
  grep -qF -- "$phrase" README.md || missing="$missing
      README.md lacks: $phrase"
done
if [ -n "$sessions" ] && [ -z "$missing" ]; then ok "README numbers match the eval"; else bad "README numbers match the eval$missing"; fi

# 4. Lint, format and types
if [ ! -d node_modules ]; then run "check tools: npm ci" npm ci --ignore-scripts --no-audit --no-fund; fi
run "lint (ESLint)" npm run -s lint
run "format (Prettier)" npm run -s format:check
run "types (TypeScript over JSDoc)" npm run -s types
run "design guide and app agree on every token" node app/scripts/check-design-tokens.mjs
if command -v uv >/dev/null 2>&1; then
  run "Python scripts: lint and format (ruff)" uv run --locked scripts/lint-python.py
else
  skip "the Python scripts (ruff)" "uv is not installed"
fi
if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  leftovers=$(git grep --untracked -n -E '(^|[^A-Za-z.])(print|NSLog|debugPrint|dump)\(' -- 'app/Evergreen/*.swift' ':!app/Evergreen/Views/Debug' ':!app/Evergreen/Background/UITestSeed.swift')
  if [ -z "$leftovers" ]; then ok "no print or NSLog in the app"; else echo "$leftovers" >"$logs/prints.log"; bad "print or NSLog left in the app" "$logs/prints.log"; fi
  run "no merge marks or trailing spaces in changes" git diff --check HEAD
fi
if command -v uv >/dev/null 2>&1; then
  log="$logs/demo.log"
  uv run --locked scripts/demo/check.py >"$log" 2>&1
  case $? in
    0) ok "live demo: every step in a headless browser, at four sizes" ;;
    3) skip "the live demo in a browser" "run uv run --locked scripts/demo/check.py install chromium" ;;
    *) bad "live demo in a headless browser" "$log" ;;
  esac
else
  skip "the live demo in a browser" "uv is not installed"
fi
run "media match their fingerprints" scripts/verify-media.sh --quick
run "the check scripts' own tests" node --test scripts/tests/*.test.mjs

# 5. No secrets in tracked files
if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then bad "secret scan needs a git checkout"
else run "no keys or tokens in tracked files" scripts/scan-secrets.sh; fi

fi

# 6. The app (optional)
if [ "$app" != no ]; then
  sim=${SIMULATOR:-iPhone 17}
  run "app: Swift format" xcrun swift-format lint --strict --recursive app
  run "app: Debug build and unit tests on $sim" xcodebuild test \
    -project app/Evergreen.xcodeproj -scheme Evergreen \
    -destination "platform=iOS Simulator,name=$sim" \
    -only-testing:EvergreenTests CODE_SIGNING_ALLOWED=NO
  run "app: Release build" xcodebuild build -project app/Evergreen.xcodeproj -scheme Evergreen -configuration Release \
    -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO -derivedDataPath "$logs/release"
  run "app: no debug seeds and no keys in the Release build" scripts/check-app-bundle.sh \
    "$logs/release/Build/Products/Release-iphonesimulator/Evergreen.app"
else
  skipped="$skipped
      the iPhone app (build and unit tests): run ./verify.sh --app"
fi
skipped="$skipped
      the UI tests: they take minutes; run EvergreenUITests in Xcode
      a real iPhone: Health, notifications and the lock screen need one (docs/ACCEPTANCE.md)
      a real AI service: it costs money; app/scripts/eval-real-ai.sh"
[ -z "$skipped" ] || { echo; echo "Not checked:$skipped"; }

echo
if [ "$failed" -eq 0 ]; then
  [ "$app" = only ] || scripts/verified-files.sh record
  echo "ALL CHECKS PASSED ($passed)"
else
  echo "$failed FAILED, $passed passed"
  exit 1
fi
