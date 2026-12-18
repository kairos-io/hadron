#!/bin/sh
# layers-changed.sh
#
# Reads changed file names, one per line, on stdin. Prints "true" when at least
# one of them is something layers.yml builds or runs, and "false" otherwise.
#
# layers.yml runs on every pull request so that its layers-ci check always
# reports, and this decides whether the layers are built at all. The list is
# the one the workflow used to carry as path filters.

set -eu

changed=false
while IFS= read -r f; do
	case "$f" in
	layers/* | .github/workflows/layers.yml) changed=true ;;
	esac
done
echo "$changed"
