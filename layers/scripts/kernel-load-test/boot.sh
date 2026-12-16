#!/bin/sh
# boot.sh ARCH MODULE=VERSION...
#
# Second half of the kernel module load test, see README.md in this directory.
# Boots the kernel and the initramfs prepare.sh wrote under QEMU, without KVM
# so it runs inside a build, and checks on the console that every module
# loaded. The loaded MODULE must report a version that starts with VERSION,
# which tells the module of the layer from an older one the kernel ships
# under the same name.
#
# When prepare.sh found the layer module signed with the key the kernel signs
# its own modules with, the kernel is booted with module.sig_enforce=1, so
# the module has to load the way it does under Secure Boot.
#
# Run it from the directory with vmlinuz, initrd.gz and signature. Writes
# console.log and result there.
set -eu

die() {
	echo "kernel-load-test: $*" >&2
	exit 1
}

[ $# -ge 2 ] || die "usage: $0 ARCH MODULE=VERSION..."
arch=$1
shift

case "$arch" in
amd64)
	qemu="qemu-system-x86_64 -M q35 -cpu max"
	console=ttyS0
	;;
arm64)
	qemu="qemu-system-aarch64 -M virt -cpu max"
	console=ttyAMA0
	;;
*)
	echo "kernel-load-test: no load test on ${arch}, skipped"
	echo "skipped: no load test on ${arch}" > result
	exit 0
	;;
esac

signature=$(cat signature)
cmdline="console=${console} loglevel=6 panic=-1 rdinit=/init"
enforced=no
if [ "$signature" = trusted ]; then
	cmdline="${cmdline} module.sig_enforce=1"
	enforced=yes
fi

# shellcheck disable=SC2086 # qemu is a command line, split on purpose
timeout 900 $qemu -m 1024 -smp 2 -display none -serial stdio -no-reboot \
	-kernel vmlinuz -initrd initrd.gz -append "$cmdline" > console.log 2>&1 || true

fail() {
	echo "---- console of the load test ----" >&2
	cat console.log >&2
	echo "----------------------------------" >&2
	die "$*"
}

grep -q '^LOAD-TEST result=' console.log || fail "the kernel did not get as far as the load test"
grep -q '^LOAD-TEST result=pass' console.log || fail "a module did not load"
for expect in "$@"; do
	module=${expect%%=*}
	version=${expect#*=}
	loaded=$(sed -n "s/^LOAD-TEST loaded ${module} version=//p" console.log | tr -d '\r')
	case "$loaded" in
	"$version"*) ;;
	*) fail "${module} loaded as version '${loaded}', expected ${version}" ;;
	esac
done

grep '^LOAD-TEST ' console.log
{
	echo "pass: $* on kernel $(sed -n 's/^LOAD-TEST kernel=//p' console.log | tr -d '\r')"
	echo "signature: ${signature}, signatures enforced: ${enforced}"
} > result
cat result
if [ "$signature" != trusted ]; then
	echo "kernel-load-test: NOTE the module signature is ${signature}. This kernel loads the module only while it does not enforce module signatures, so not under Secure Boot."
fi
