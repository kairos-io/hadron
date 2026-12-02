#!/bin/sh
#
# Exercises tests/workflow-secret-gates.sh on a scratch copy of the repository
# layout it reads, so each case is a workflow written for the purpose.
#
# A job switched off with a constant false condition cannot reach the quay
# login, and the gate script must accept both spellings of that condition:
# zizmor flags `${{ false }}` as obfuscated, so the workflows use the bare
# `false`. A job with a condition that can be true must still fail.

set -eu

repo_root=$(cd "$(dirname "$0")/.." && pwd)

scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT

failures=0

# Runs the gate script against the real PR_multiarch.yml and
# pr-cache-cleanup.yml plus one extra workflow whose single job has the given
# condition and a quay login step, then compares the exit status.
check() {
	name=$1
	condition=$2
	want=$3

	root="$scratch/$(echo "$name" | tr -c 'A-Za-z0-9\n' _)"
	mkdir -p "$root/tests" "$root/.github/workflows"
	cp "$repo_root/tests/workflow-secret-gates.sh" "$root/tests/"
	cp "$repo_root/.github/workflows/PR_multiarch.yml" \
		"$repo_root/.github/workflows/pr-cache-cleanup.yml" "$root/.github/workflows/"
	cat >"$root/.github/workflows/PR_extra.yml" <<EOF
name: extra

on:
  pull_request:

jobs:
  login:
    if: $condition
    runs-on: ubuntu-latest
    steps:
      - name: Log in to quay.io for cache
        uses: docker/login-action@8aa5831fb8d48d8f76594c7ddde61ae58019f550 # v4.8.0
        with:
          registry: quay.io
          username: \${{ secrets.QUAY_IO_USERNAME }}
          password: \${{ secrets.QUAY_IO_PASSWORD }}
EOF

	if sh "$root/tests/workflow-secret-gates.sh" >"$root/out" 2>&1; then
		got=0
	else
		got=$?
	fi
	if [ "$got" = "$want" ]; then
		echo "ok: $name"
	else
		echo "FAIL: $name: want exit $want, got $got" >&2
		sed 's/^/    /' "$root/out" >&2
		failures=$((failures + 1))
	fi
}

check 'if: ${{ false }} is switched off' '${{ false }}' 0
check 'if: false is switched off' 'false' 0
check 'if: ${{ true }} is not gated' '${{ true }}' 1

if [ "$failures" -ne 0 ]; then
	echo "$failures case(s) failed" >&2
	exit 1
fi

echo "All workflow secret gate script cases passed"
