#!/usr/bin/env bash
#
# Runs release-commit.sh against a throwaway git repo and checks which
# green commit it picks.

set -euo pipefail

SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/release-commit.sh"

failed=0
passed=0
dir="$(mktemp -d)"
trap 'rm -rf "$dir"' EXIT

commit() {
  git -c user.name=t -c user.email=t@t commit -q "$@"
  git rev-parse HEAD
}

cd "$dir"
git init -q
mkdir -p .github/workflows
echo a > .github/workflows/build.yml
git add .
base=$(commit -m "chore: base")
echo x > file
git add file
code=$(commit -m "fix: code only")
echo b > .github/workflows/build.yml
git add .
wf=$(commit -m "ci: bump an action")
echo y > file
git add file
head=$(commit -m "fix: after the workflow change")

# check <want> <candidate>...: candidates are fed newest first.
check() {
  local want="$1" got
  shift
  got="$(printf '%s\n' "$@" | "$SCRIPT" "${head}")" || got="<error>"
  if [ "$got" = "$want" ]; then
    passed=$((passed + 1))
  else
    echo "FAIL: want '$want', got '$got' for: $*" >&2
    failed=$((failed + 1))
  fi
}

check "$head" "$head" "$wf" "$code"
check "$wf" "$wf" "$code"
# Green commits from before the workflow change cannot be tagged.
check '' "$code" "$base"
check '' 
# Unknown commits (not fetched) are skipped.
check "$wf" 0000000000000000000000000000000000000000 "$wf"

echo "release-commit: $passed passed, $failed failed"
[ "$failed" -eq 0 ]
