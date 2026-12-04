#!/bin/bash
# Checks that a release can be cut for the given version (e.g. 1.2.0):
# the current commit is on main (or on a hotfix/* branch), the project's
# version matches, and the changelog has an entry for it.
set -euo pipefail
cd "$(dirname "$0")/.."

version="${1:?Usage: scripts/check-release.sh <version>}"
fail() { echo "error: $*" >&2; exit 1; }

project_version=$(xcodebuild -project Kira.xcodeproj -target Kira -showBuildSettings 2>/dev/null \
  | awk '$1 == "MARKETING_VERSION" { print $3 }')
[ "$project_version" = "$version" ] \
  || fail "tag is $version but MARKETING_VERSION is ${project_version:-unset}. Bump the version in a pull request first."

git fetch --quiet origin '+refs/heads/main:refs/remotes/origin/main' \
  '+refs/heads/hotfix/*:refs/remotes/origin/hotfix/*' 2>/dev/null || true
on_release_branch=no
for branch in $(git for-each-ref --format='%(refname)' refs/remotes/origin/main 'refs/remotes/origin/hotfix/*'); do
  if git merge-base --is-ancestor HEAD "$branch"; then on_release_branch=yes; break; fi
done
[ "$on_release_branch" = yes ] \
  || fail "this commit is not on main or a hotfix branch. Releases are tagged there only."

scripts/release-notes.sh "$version" > /dev/null \
  || fail "CHANGELOG.md has no section for $version."

echo "Release $version: version, branch and changelog all check out."
