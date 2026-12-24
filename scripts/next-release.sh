#!/bin/bash
# Work out the next release from the commits since the last version tag.
#
# Usage: next-release.sh [notes-file]
#
# Prints the next version, or nothing if no commit calls for a release, and
# writes release notes to notes-file if given. Follows Conventional Commits:
# a breaking change bumps major, `feat` minor, and `fix`, `perf` or `revert` patch.
set -euo pipefail

last_tag=$(git describe --tags --abbrev=0 --match 'v[0-9]*.[0-9]*.[0-9]*')
IFS=. read -r major minor patch <<< "${last_tag#v}"

subjects=$(git log --no-merges --format='%s (%h)' "$last_tag..HEAD")
bodies=$(git log --no-merges --format='%b' "$last_tag..HEAD")

matching() { grep -E "^($1)(\([^)]*\))?!?: " <<< "$subjects" || true; }
breaking=$(grep -E '^[a-z]+(\([^)]*\))?!: ' <<< "$subjects" || true)
features=$(matching 'feat')
fixes=$(matching 'fix|perf|revert')

if [ -n "$breaking" ] || grep -qE '^BREAKING[ -]CHANGE: ' <<< "$bodies"; then
  version="$((major + 1)).0.0"
elif [ -n "$features" ]; then
  version="$major.$((minor + 1)).0"
elif [ -n "$fixes" ]; then
  version="$major.$minor.$((patch + 1))"
else
  exit 0
fi

section() {
  if [ -n "$2" ]; then
    printf '### %s\n\n%s\n\n' "$1" "$(sed -E 's/^[a-z]+(\([^)]*\))?!?: /- /' <<< "$2")"
  fi
}

if [ $# -gt 0 ]; then
  {
    section 'Breaking changes' "$breaking"
    section 'Features' "$features"
    section 'Fixes' "$fixes"
    if [ -n "${GITHUB_REPOSITORY:-}" ]; then
      echo "**Full changelog**: https://github.com/$GITHUB_REPOSITORY/compare/$last_tag...v$version"
    fi
  } > "$1"
fi

echo "$version"
