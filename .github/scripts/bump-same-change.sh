#!/bin/sh
#
# Says whether the bump the autobumper just committed is the change its bump
# branch already carries.
#
#   bump-same-change.sh <base> <new> <pushed>
#
#   <base>    the commit the new bump was made on (origin/main)
#   <new>     the new bump commit
#   <pushed>  the bump branch as it is on the remote
#
# Exit 0: the same change, there is nothing to push.
# Exit 1: a different change, or <pushed> does not exist.
# Exit 2: a wrong call, or <base> or <new> is not a commit.
#
# The autobumper rebuilds the bump branch on main every night, so the commit
# is new every night even when the bump is not. Pushing it restarts every
# check of the open pull request and takes it out of the merge queue, for a
# change nobody made. kairos-io/hadron#966 (kernel 7.3.9) was pushed on
# 2026-12-16 and on 2026-12-17 with the same eight one-line changes, lost its
# green run both times, and missed the v0.8.2 release.
#
# Two changes are the same when `git patch-id --stable` gives them the same
# id on a diff without context lines: the same lines removed and added in the
# same files, wherever main has moved them to. Context lines are left out
# because main moves every day and changes the lines around the bump.
# Anything else on the pushed branch, like a commit somebody added to it,
# gives another id.
#
# The pushed branch is measured from where it left the history of <base>, so
# it does not matter how far main has moved since. A same change is still
# pushed again when the pushed branch no longer merges into <base> cleanly:
# the open pull request could not merge as it is.

set -eu

if [ $# -ne 3 ]; then
	echo "usage: bump-same-change.sh <base> <new> <pushed>" >&2
	exit 2
fi
base=$1
new=$2
pushed=$3

for rev in "$base" "$new"; do
	if ! git rev-parse --verify --quiet "${rev}^{commit}" > /dev/null; then
		echo "bump-same-change.sh: ${rev} is not a commit" >&2
		exit 2
	fi
done
git rev-parse --verify --quiet "${pushed}^{commit}" > /dev/null || exit 1

fork=$(git merge-base "$base" "$pushed") || exit 1

change_id() {
	git diff -U0 --no-color --no-ext-diff "$1" "$2" | git patch-id --stable | cut -d' ' -f1
}

new_id=$(change_id "$base" "$new")
pushed_id=$(change_id "$fork" "$pushed")

[ -n "$new_id" ] && [ "$new_id" = "$pushed_id" ] || exit 1

git merge-tree --write-tree "$base" "$pushed" > /dev/null 2>&1
