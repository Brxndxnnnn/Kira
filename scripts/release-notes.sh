#!/bin/bash
# Prints the CHANGELOG.md section for a version (e.g. 1.2.0). Fails if there is none.
set -euo pipefail
cd "$(dirname "$0")/.."

version="${1:?Usage: scripts/release-notes.sh <version>}"
notes=$(awk -v version="$version" '
  /^## \[/ { printing = (index($0, "## [" version "]") == 1); next }
  printing { print }
' CHANGELOG.md)

# Trim blank lines at both ends.
notes=$(printf '%s\n' "$notes" | sed -e '/./,$!d' | sed -e :a -e '/^\n*$/{$d;N;ba' -e '}')
[ -n "$notes" ] || { echo "No changelog section for $version" >&2; exit 1; }
printf '%s\n' "$notes"
