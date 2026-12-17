#!/bin/sh
# Remembers what ./verify.sh last passed on, so a fix can't be committed with something else in it.
#   scripts/verified-files.sh record    notes the fingerprint of every changed file (verify.sh does this)
#   scripts/verified-files.sh check     every staged file must still be the one that was checked
set -eu
cd "$(git rev-parse --show-toplevel 2>/dev/null)" || exit 0
note="$(git rev-parse --git-dir)/evergreen-verified"
case "${1:-}" in
  record)
    { git diff --name-only --diff-filter=d HEAD 2>/dev/null; git ls-files --others --exclude-standard; } | sort -u |
      while IFS= read -r file; do printf '%s %s\n' "$(git hash-object -- "$file")" "$file"; done >"$note"
    ;;
  check)
    [ -f "$note" ] || { echo "Run ./verify.sh before committing a fix."; exit 1; }
    git diff --cached --name-only --diff-filter=d | while IFS= read -r file; do
      staged=$(git rev-parse ":$file")
      grep -qxF -- "$staged $file" "$note" || { echo "$file changed after ./verify.sh passed. Run it again."; exit 1; }
    done
    ;;
  *) echo "record or check"; exit 2 ;;
esac
