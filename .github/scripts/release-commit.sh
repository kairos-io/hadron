#!/usr/bin/env bash
#
# release-commit.sh <main ref>: reads candidate commits on stdin, newest
# first (the heads of green main builds), and prints the first one whose
# .github/workflows matches <main ref>. Prints nothing when none does.
#
# The release job tags through the releases API with the workflow's
# GITHUB_TOKEN. GitHub refuses that token a new ref on a commit whose
# workflow files differ from the default branch (HTTP 403 "Resource not
# accessible by integration"), so such a commit cannot be released.

set -euo pipefail

main="${1:?usage: release-commit.sh <main ref>}"

while read -r sha; do
  [ -n "${sha}" ] || continue
  git cat-file -e "${sha}^{commit}" 2>/dev/null || continue
  if git diff --quiet "${sha}" "${main}" -- .github/workflows; then
    echo "${sha}"
    exit 0
  fi
done
