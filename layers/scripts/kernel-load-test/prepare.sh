#!/bin/sh
# prepare.sh MODULE...
#
# First half of the kernel module load test, see README.md in this directory.
# Runs on the Hadron base image with the layer copied over it, which is the
# image a user of the layer builds. It does what that user does, depmod, and
# then asks modprobe which files it would insert for each MODULE. Those files
# go into an initramfs next to a static busybox, for boot.sh to boot under the
# kernel of this very image.
#
# It fails when:
#   - the layer ships modules for another kernel than this Hadron release runs
#   - modprobe resolves MODULE to a file outside updates/, so the module of the
#     layer loses to one the kernel already ships (the in-tree DRBD 8, say)
#
# Writes to /load-test/out: vmlinuz, initrd.gz, resolved (what modprobe
# resolved) and signature (trusted, untrusted or unsigned).
set -eu

die() {
	echo "kernel-load-test: $*" >&2
	exit 1
}

[ $# -ge 1 ] || die "usage: $0 MODULE..."

out=/load-test/out
root=/load-test/root
[ -x "$root/bin/busybox" ] || die "$root/bin/busybox is missing: copy a static busybox there first"
[ -f "$root/init" ] || die "$root/init is missing"

kver=$(cat /boot/kernel-release)
[ -f "/boot/vmlinuz-${kver}" ] || die "no /boot/vmlinuz-${kver} in this image"
moddir="/usr/lib/modules/${kver}"
if [ ! -d "${moddir}/updates" ]; then
	others=
	for dir in /usr/lib/modules/*/updates; do
		[ -d "$dir" ] && others="${others} $(basename "$(dirname "$dir")")"
	done
	die "this Hadron image runs kernel ${kver}, and the layer ships no module for it. The layer has modules for:${others:- none}"
fi

mkdir -p "$out" "$root/modules" "$root/proc" "$root/sys" "$root/dev"
chmod 755 "$root/init"
: > "$out/resolved"
: > "$root/module-names"

# What a user of the layer runs so the modules under updates/ are indexed.
depmod "$kver"

count=0
layer_module=
for module in "$@"; do
	printf '%s\n' "$module" >> "$root/module-names"
	modprobe --show-depends --set-version "$kver" "$module" > "$out/depends" ||
		die "modprobe cannot resolve ${module} for kernel ${kver}"
	# The last line is the module itself, the ones before it its dependencies.
	file=$(awk '$1 == "insmod" { f = $2 } END { print f }' "$out/depends")
	case "$file" in
	*/updates/*) [ -n "$layer_module" ] || layer_module=$file ;;
	*) die "modprobe resolves ${module} to ${file}, not to the module of the layer under ${moddir}/updates" ;;
	esac
	while read -r verb path _; do
		[ "$verb" = insmod ] || continue
		grep -qxF "$path" "$out/resolved" && continue
		printf '%s\n' "$path" >> "$out/resolved"
		count=$((count + 1))
		name=$(printf '%02d-%s' "$count" "$(basename "$path")")
		case "$path" in
		*.zst) zstd -dq "$path" -o "$root/modules/${name%.zst}" ;;
		*.xz) xz -dc "$path" > "$root/modules/${name%.xz}" ;;
		*.gz) gzip -dc "$path" > "$root/modules/${name%.gz}" ;;
		*) cp "$path" "$root/modules/$name" ;;
		esac
	done < "$out/depends"
done
rm -f "$out/depends"

# A kernel that enforces module signatures, which Secure Boot switches on,
# loads the layer module only when it is signed with a key the kernel trusts.
# The kernel signs its own modules with that key, so compare the two signers.
kernel_module=$(find "${moddir}/kernel" -type f -name '*.ko*' | sort | head -n 1)
kernel_signer=$(modinfo -F sig_key "$kernel_module")
layer_signer=$(modinfo -F sig_key "$layer_module")
if [ -z "$layer_signer" ]; then
	signature=unsigned
elif [ "$layer_signer" = "$kernel_signer" ]; then
	signature=trusted
else
	signature=untrusted
fi
printf '%s\n' "$signature" > "$out/signature"
echo "kernel-load-test: ${layer_module} signature is ${signature} (signer ${layer_signer:-none}, the kernel signs its modules with ${kernel_signer:-nothing})"

cp "/boot/vmlinuz-${kver}" "$out/vmlinuz"
(cd "$root" && find . | busybox cpio -o -H newc | gzip -1) > "$out/initrd.gz"
echo "kernel-load-test: modprobe resolved, in load order:"
cat "$out/resolved"
