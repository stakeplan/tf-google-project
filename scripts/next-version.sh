#!/usr/bin/env bash
# Print the next vMAJOR.MINOR.PATCH tag for this repository.
# The current version is the highest existing v#.#.# tag, or v0.0.0 if none exist.
#
#   ./scripts/next-version.sh           # patch
#   ./scripts/next-version.sh patch
#   ./scripts/next-version.sh minor
#   ./scripts/next-version.sh major

set -euo pipefail

bump="${1:-patch}"
case "$bump" in
  patch | minor | major) ;;
  *)
    echo "Usage: $0 [patch|minor|major]" >&2
    exit 1
    ;;
esac

if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  echo "Must be run inside the git repository." >&2
  exit 1
fi

latest="$(git tag -l | grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' | sort -V | tail -n 1 || true)"

if [[ -z "$latest" ]]; then
  major=0
  minor=0
  patch=0
else
  version="${latest#v}"
  IFS=. read -r major minor patch <<<"$version"
fi

case "$bump" in
  major)
    major=$((major + 1))
    minor=0
    patch=0
    ;;
  minor)
    minor=$((minor + 1))
    patch=0
    ;;
  patch)
    patch=$((patch + 1))
    ;;
esac

echo "v${major}.${minor}.${patch}"
