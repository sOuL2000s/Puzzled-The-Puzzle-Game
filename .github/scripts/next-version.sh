#!/usr/bin/env bash
# Works out the next release version from Conventional Commits since the last tag.
#
#   feat!: ... or a "BREAKING CHANGE" footer  -> major bump
#   feat: ...                                 -> minor bump
#   anything else (fix:, chore:, docs: ...)   -> patch bump
#
# A new tag is only produced when files under app/ changed (mobile releases).
# Outputs (written to $GITHUB_OUTPUT when running in Actions):
#   tag              e.g. v1.4.2, or empty when no app release is needed
#   app_changed      true | false
#   backend_changed  true | false
set -euo pipefail

EMPTY_TREE=4b825dc642cb6eb9a060e54bf8d69288fbee4904

emit() {
  if [ -n "${GITHUB_OUTPUT:-}" ]; then
    echo "$1=$2" >> "$GITHUB_OUTPUT"
  fi
  echo "$1=$2"
}

last_tag=$(git describe --tags --abbrev=0 --match 'v[0-9]*.[0-9]*.[0-9]*' 2>/dev/null || true)

if [ -z "$last_tag" ]; then
  next="v1.0.0"
  base="$EMPTY_TREE"
else
  base="$last_tag"
  msgs=$(git log "$last_tag..HEAD" --format='%s%n%b')
  IFS=. read -r major minor patch <<< "${last_tag#v}"
  if grep -Eq 'BREAKING CHANGE|^[a-zA-Z]+(\([^)]*\))?!:' <<< "$msgs"; then
    major=$((major + 1)); minor=0; patch=0
  elif grep -Eq '^feat(\([^)]*\))?:' <<< "$msgs"; then
    minor=$((minor + 1)); patch=0
  else
    patch=$((patch + 1))
  fi
  next="v${major}.${minor}.${patch}"
fi

app_changed=false
backend_changed=false
[ -n "$(git diff --name-only "$base" HEAD -- app)" ] && app_changed=true
[ -n "$(git diff --name-only "$base" HEAD -- backend)" ] && backend_changed=true

tag=""
[ "$app_changed" = true ] && tag="$next"

emit app_changed "$app_changed"
emit backend_changed "$backend_changed"
emit tag "$tag"
