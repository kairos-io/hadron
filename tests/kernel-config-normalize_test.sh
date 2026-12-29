#!/bin/sh
# Guard hack/normalize-kernel-config.sh, which keeps a change that does not
# alter the kernel out of the kernel build's cache key and out of the pull
# requests the autobumper opens.
#
# It has to drop what a toolchain bump rewrites on its own (the gcc version
# text, comments, blank lines) and keep everything that is a setting or that
# says which kernel the config is for. Dropping a setting would build another
# kernel, and keeping noise would bring back the rebuild.

set -eu

repo_root=$(cd "$(dirname "$0")/.." && pwd)
script=$repo_root/hack/normalize-kernel-config.sh
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

fail=0
check() {
    if [ "$1" != "$2" ]; then
        echo "FAIL: $3" >&2
        fail=1
    else
        echo "ok: $3"
    fi
}

cat > "$work/base.config" <<'CFG'
#
# Automatically generated file; DO NOT EDIT.
# Linux/x86_64 7.3.10 Kernel Configuration
#
CONFIG_CC_VERSION_TEXT="gcc-15 (Debian 15.3.0-5) 15.3.0"
CONFIG_CC_IS_GCC=y
CONFIG_GCC_VERSION=150300

#
# General setup
#
CONFIG_SWAP=y
# CONFIG_KERNEL_BZIP2 is not set
CONFIG_KERNEL_ZSTD=y
CFG

# A gcc package bump, a retitled section and an extra blank line.
sed -e 's/15.3.0-5/15.3.0-8/' -e 's/^# General setup/# General settings/' \
    -e 's/^CONFIG_SWAP=y/\nCONFIG_SWAP=y/' "$work/base.config" > "$work/toolchain.config"
check "$("$script" "$work/base.config")" "$("$script" "$work/toolchain.config")" \
    "a gcc version, comment and blank line change normalizes to the same text"

sed -e 's/^# CONFIG_KERNEL_BZIP2 is not set/CONFIG_KERNEL_BZIP2=y/' "$work/base.config" > "$work/option.config"
differs=1
[ "$("$script" "$work/base.config")" != "$("$script" "$work/option.config")" ] || differs=0
check $differs 1 "an option switched on from 'is not set' stays visible"

sed -e '/^CONFIG_SWAP=y/d' "$work/base.config" > "$work/removed.config"
differs=1
[ "$("$script" "$work/base.config")" != "$("$script" "$work/removed.config")" ] || differs=0
check $differs 1 "a removed option stays visible"

sed -e 's/7.3.10/7.4.0/' "$work/base.config" > "$work/kernel.config"
differs=1
[ "$("$script" "$work/base.config")" != "$("$script" "$work/kernel.config")" ] || differs=0
check $differs 1 "the kernel version in the header stays visible"

check "$("$script" "$work/base.config" | grep -c '^# Linux/')" 1 "the header line is kept"
check "$("$script" "$work/base.config" | grep -c '^# CONFIG_KERNEL_BZIP2 is not set$')" 1 "an 'is not set' line is kept"
check "$("$script" "$work/base.config" | grep -c 'CC_VERSION_TEXT')" 0 "the gcc version text is dropped"

# --update keeps the committed file when only the noise changed.
cp "$work/base.config" "$work/old.config"
"$script" --update "$work/old.config" "$work/toolchain.config" > /dev/null
check "$(cmp -s "$work/old.config" "$work/base.config" && echo same)" same \
    "--update leaves the committed file alone when only the toolchain text changed"

"$script" --update "$work/old.config" "$work/option.config" > /dev/null
check "$(cmp -s "$work/old.config" "$work/option.config" && echo same)" same \
    "--update takes the new file when an option changed"

cp "$work/base.config" "$work/old.config"
"$script" --update "$work/old.config" "$work/kernel.config" > /dev/null
check "$(cmp -s "$work/old.config" "$work/kernel.config" && echo same)" same \
    "--update takes the new file on a kernel bump"

# No committed config loses a setting to the normalizer.
for cfg in "$repo_root"/files/kernel/*.config; do
    name=$(basename "$cfg")
    want=$(grep -cE '^(CONFIG_[A-Za-z0-9_]+=|# CONFIG_[A-Za-z0-9_]+ is not set$)' "$cfg")
    want=$((want - $(grep -c '^CONFIG_CC_VERSION_TEXT=' "$cfg")))
    got=$("$script" "$cfg" | grep -cE '^(CONFIG_[A-Za-z0-9_]+=|# CONFIG_[A-Za-z0-9_]+ is not set$)')
    check "$got" "$want" "$name keeps all $want settings"
    check "$("$script" "$cfg" | grep -c '^# Linux/')" 1 "$name keeps its kernel header"
done

exit $fail
