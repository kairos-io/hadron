#!/bin/sh
# normalize-kernel-config.sh FILE
# normalize-kernel-config.sh --update OLD NEW
#
# A kernel .config carries lines that change when the build toolchain moves
# and the kernel does not: CONFIG_CC_VERSION_TEXT holds the exact gcc package
# version, and the comments and blank lines are only there to read it. None of
# them changes what the kernel is built with, and the kernel build writes the
# toolchain ones again itself. A change to one of them alone, say a Debian gcc
# package bump, used to open a pull request and then rebuild every kernel,
# because the config is copied into the kernel stages and keyed on its content.
#
# The first form prints FILE without those lines. It keeps every option, every
# "# CONFIG_X is not set" line (a real setting that happens to be a comment) and
# the "# Linux/<arch> <version> Kernel Configuration" header, so a kernel bump
# still shows up and the quick-checks staleness test still finds its version.
#
# The second form is for `make update-kernel-configs`. NEW is a freshly
# resolved config and OLD the committed one: OLD stays untouched when the two
# are the same once normalized, and is replaced by NEW otherwise.

set -eu

normalize() {
    sed -e '/^CONFIG_CC_VERSION_TEXT=/d' \
        -e '/^$/d' \
        -e '/^# CONFIG_.* is not set$/b' \
        -e '/^# Linux\//b' \
        -e '/^#/d' \
        "$1"
}

case "${1:-}" in
--update)
    [ $# -eq 3 ] || { echo "usage: $0 --update OLD NEW" >&2; exit 2; }
    old=$2
    new=$3
    if [ -f "$old" ] && [ "$(normalize "$old")" = "$(normalize "$new")" ]; then
        echo "$old: only the toolchain version or comments changed, kept as is"
    else
        cp "$new" "$old"
    fi
    ;;
'' | -*)
    echo "usage: $0 FILE | $0 --update OLD NEW" >&2
    exit 2
    ;;
*)
    [ $# -eq 1 ] || { echo "usage: $0 FILE" >&2; exit 2; }
    normalize "$1"
    ;;
esac
