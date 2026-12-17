#!/bin/sh
#
# Exercises .github/scripts/bump-same-change.sh, the autobumper's check that
# the bump it just committed is the one its branch already carries.
#
# Every case builds the branches the autobumper sees in a throwaway
# repository: `main`, the bump branch as it was pushed the night before, and
# the bump committed again on today's main. The first case is
# kairos-io/hadron#966: the same kernel bump on a main that had moved
# somewhere else in the same files.

set -eu

repo_root=$(cd "$(dirname "$0")/.." && pwd)
script="$repo_root/.github/scripts/bump-same-change.sh"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

export GIT_CONFIG_GLOBAL=/dev/null
export GIT_CONFIG_SYSTEM=/dev/null
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.com
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.com

failures=0
n=0

# new_repo: a fresh repository on `main` with the two files a bump edits.
new_repo() {
	n=$((n + 1))
	mkdir "$work/$n"
	cd "$work/$n"
	git init -q -b main .
	cat > Dockerfile <<'EOF'
ARG ALPINE_VERSION=3.25.0
ARG BASH_VERSION=5.3
ARG BISON_VERSION=3.8.2
ARG FLEX_VERSION=2.7.21
ARG GCC_VERSION=15.2.0
ARG GLIB_VERSION=2.90.1
ARG KERNEL_VERSION=7.3.8
ARG MUSL_VERSION=1.2.6
ARG OPENSSH_VERSION=10.6p2
ARG SHADOW_VERSION=4.20.4
ARG ZLIB_VERSION=1.3.1
EOF
	cat > sources.yaml <<'EOF'
flex:
  version: 2.7.21
  sha256: aaaa
linux:
  version: 7.3.8
  sha256: bbbb
shadow:
  version: 4.20.4
  sha256: cccc
EOF
	git add Dockerfile sources.yaml
	git commit -q -m "main"
}

# bump <kernel version>: commit the kernel bump on the branch checked out.
bump() {
	sed -i "s/^ARG KERNEL_VERSION=.*/ARG KERNEL_VERSION=$1/" Dockerfile
	sed -i "s/^  version: 7\.3\.8$/  version: $1/" sources.yaml
	git commit -q -a -m "bump kernel to $1"
}

# on_main <sed expression> <file>: main moves on.
on_main() {
	git checkout -q main
	sed -i "$1" "$2"
	git commit -q -a -m "main moves"
}

# expect <name> <exit code> <base> <new> <pushed>
expect() {
	name=$1
	want=$2
	shift 2
	got=0
	sh "$script" "$@" 2> /dev/null || got=$?
	if [ "$got" -eq "$want" ]; then
		echo "ok: $name"
	else
		echo "FAIL: $name: want exit $want, got $got" >&2
		failures=$((failures + 1))
	fi
}

# The night before: the bump is pushed. Today main has another flex and
# another shadow, far from the kernel lines, and the same bump is committed
# on it.
new_repo
git checkout -q -b pushed
bump 7.3.9
on_main 's/^ARG FLEX_VERSION=.*/ARG FLEX_VERSION=2.7.22/' Dockerfile
on_main 's/^  version: 4\.20\.4$/  version: 4.20.5/' sources.yaml
git checkout -q -b new
bump 7.3.9
expect "the same bump on a main that moved elsewhere is not pushed again" 0 main new pushed

new_repo
git checkout -q -b pushed
bump 7.3.9
git checkout -q -b new main
GIT_COMMITTER_DATE="2030-01-01T00:00:00Z" bump 7.3.9
expect "the same bump on the same main is not pushed again" 0 main new pushed

new_repo
git checkout -q -b pushed
bump 7.3.9
git checkout -q -b new main
bump 7.3.10
expect "a newer version is pushed" 1 main new pushed

new_repo
git checkout -q -b pushed
bump 7.3.9
git checkout -q -b new main
sed -i 's/^ARG GLIB_VERSION=.*/ARG GLIB_VERSION=2.90.2/' Dockerfile
bump 7.3.9
expect "one more package in the same group is pushed" 1 main new pushed

# main changed the line right above the kernel one, so the pull request that
# is open may not merge any more.
new_repo
git checkout -q -b pushed
bump 7.3.9
on_main 's/^ARG GLIB_VERSION=.*/ARG GLIB_VERSION=2.90.2/' Dockerfile
git checkout -q -b new
bump 7.3.9
expect "the same bump next to a line main changed is pushed" 1 main new pushed

new_repo
git checkout -q -b pushed
bump 7.3.9
echo "a fix somebody pushed" > note.txt
git add note.txt
git commit -q -m "fix by hand"
git checkout -q -b new main
bump 7.3.9
expect "a branch that carries one more commit is pushed" 1 main new pushed

new_repo
git checkout -q -b new
bump 7.3.9
expect "a branch that is not on the remote is pushed" 1 main new origin/bumps-kernel-and-boot

new_repo
git checkout -q -b new
bump 7.3.9
expect "a base that is not a commit is an error" 2 no-such-ref new new
expect "a new bump that is not a commit is an error" 2 main no-such-ref new
expect "two arguments are an error" 2 main new

if [ "$failures" -ne 0 ]; then
	echo "$failures check(s) failed" >&2
	exit 1
fi

echo "all bump-same-change checks passed"
