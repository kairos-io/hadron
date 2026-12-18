#!/bin/sh
# Runs .github/scripts/layers-changed.sh against lists of changed files.

set -eu

filter="$(cd "$(dirname "$0")/.." && pwd)/.github/scripts/layers-changed.sh"
fail=0

# expect <want> <file>...: the filter prints <want> for the files given.
expect() {
	want="$1"
	shift
	got="$(printf '%s\n' "$@" | sh "$filter")"
	if [ "$got" != "$want" ]; then
		echo "FAIL: want $want, got $got for: $*" >&2
		fail=1
	fi
}

expect true layers/drbd/Dockerfile
expect true layers/docker-bake.hcl
expect true layers/kernels.yaml
expect true .github/workflows/layers.yml
expect false Dockerfile
expect false README.md
expect false .github/workflows/layers-canary.yml
expect false .github/workflows/PR_multiarch.yml
expect false files/kernel/default.config
# A directory that only starts with the same letters is not the layers.
expect false layers-notes/readme.txt
# A file moved out of layers/ is listed under both names, and the old one counts.
expect true docs-layers-README.md layers/README.md
# One layers file in a long list is enough.
expect true docs/a.md Makefile layers/zfs/Dockerfile files/login.defs

# No changed files at all.
if [ "$(printf '' | sh "$filter")" != false ]; then
	echo "FAIL: an empty list must print false" >&2
	fail=1
fi

[ "$fail" -eq 0 ] && echo "layers-changed tests passed"
exit "$fail"
