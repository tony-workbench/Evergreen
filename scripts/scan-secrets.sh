#!/bin/sh
# Looks for keys and tokens. Prints the file and the kind of key, never what was found, and exits 1 when there are any.
#
#   scripts/scan-secrets.sh            every tracked and new file of this checkout
#   scripts/scan-secrets.sh FOLDER     every file in a folder, such as a built app
set -u
kinds='Google API key=AIza[0-9A-Za-z_-]{35}
AI service key=sk-[A-Za-z0-9_-]{20,}
private key=-----BEGIN [A-Z ]*PRIVATE KEY-----
GitHub token=gh[pousr]_[A-Za-z0-9]{36}
Slack token=xox[abprs]-[A-Za-z0-9-]{10,}
AWS key=AKIA[0-9A-Z]{16}
Google client id=[0-9]{8,}-[a-z0-9]{20,}\.apps\.googleusercontent\.com
FAL key=[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}:[0-9a-f]{32}'
pattern=$(printf '%s\n' "$kinds" | sed 's/^[^=]*=//' | paste -sd '|' -)

# The scan must be able to find something before an empty answer means anything.
made_up="AIza$(printf 'x%.0s' 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35)"
printf '%s\n' "$made_up" | grep -q -E -- "$pattern" || { echo "the scan does not find a made-up key"; exit 1; }

list=$(mktemp)
problems=$(mktemp)
trap 'rm -f "$list" "$problems"' EXIT
if [ $# -gt 0 ]; then
  [ -d "$1" ] || { echo "no such folder: $1"; exit 1; }
  find "$1" -type f -print0 >"$list"
  text="-a"
else
  git ls-files -z --cached --others --exclude-standard --deduplicate >"$list" || exit 1
  text="-I"
fi
[ -s "$list" ] || { echo "no files to scan"; exit 1; }
# shellcheck disable=SC2086
found=$(xargs -0 grep $text -s -l -E -- "$pattern" <"$list" 2>"$problems")
if [ -s "$problems" ]; then echo "the scan could not run:"; head -3 "$problems"; exit 1; fi
[ -n "$found" ] || exit 0
echo "keys or tokens found in:"
printf '%s\n' "$found" | while IFS= read -r file; do
  printf '%s\n' "$kinds" | while IFS= read -r kind; do
    if grep -q -a -E -- "${kind#*=}" "$file"; then echo "  $file: ${kind%%=*}"; fi
  done
done
exit 1
