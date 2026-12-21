# OpenZFS kernel module + userspace tools, packaged as a Hadron layer.
#
# Built like the drbd layer: the module is compiled against a kernel tree
# prepared from the toolchain's own .config and Module.symvers, and installed
# under /usr/lib/modules/$(KERNELRELEASE)/updates/. Unlike DRBD there is no
# in-tree ZFS, so updates/ only keeps the layout consistent across layers.
#
# A kernel module is tied to the exact kernel it is built against, so three
# build arguments name one Hadron release and must agree:
#   HADRON_TOOLCHAIN_VERSION  the hadron-toolchain image the module is built in
#   HADRON_VERSION            the hadron image the module is tested on
#   KERNEL_VERSION            the kernel of that release
# CI supplies them from docker-bake.hcl and kernels.yaml. The defaults are for
# a standalone build and are not kept current. The consumer must run that
# Hadron release, with the default kernel: the hadron-cloud kernel has the
# same release string and another configuration, and refuses this module.
#
# CI builds this layer once per kernel of kernels.yaml
# that the pinned OpenZFS release supports. Each release declares the newest
# kernel series it supports in META (Linux-Maximum), and configure refuses a
# newer kernel:
#     Cannot build against kernel version 7.3.1-hadron.
#     The maximum supported kernel version is 7.2.
# docker-bake.hcl keeps that value as ZFS_LINUX_MAXIMUM and skips the kernels
# above it. To build for a Hadron whose kernel the pinned release does not
# support, build your own from a newer OpenZFS release or from master:
#     docker build --build-arg HADRON_TOOLCHAIN_VERSION=<hadron version> \
#                  --build-arg HADRON_VERSION=<hadron version> \
#                  --build-arg KERNEL_VERSION=<kernel of that hadron version> \
#                  --build-arg ZFS_VERSION=<release that supports it> zfs
#
# ZFS_VERSION stays the first *_VERSION argument with a default: the image is
# tagged with it (scripts/layer-matrix.rb).
ARG ZFS_VERSION=2.4.5
ARG TIRPC_VERSION=1.3.6
ARG TIRPC_SHA256=bbd26a8f0df5690a62a47f6aa30f797f3ef8d02560d1bc449a83066b5a1d3508
ARG HADRON_TOOLCHAIN_VERSION=v0.8.1
ARG HADRON_VERSION=v0.8.1
ARG KERNEL_VERSION=7.3.8
# Where Hadron republishes the sources it builds from, see sources.yaml at the
# root of this repository.
ARG SOURCES_REPO=ghcr.io/kairos-io/hadron-sources
# The image the load test takes a static busybox and QEMU from.
ARG LOAD_TEST_IMAGE=alpine:3.25.0@sha256:69447917796609cfd4bc55d0e4989e311549510ca3c5ee4eb768e25dce5f78bc

# The kernel source, the same tarball the Hadron kernel of this release was
# built from, checksum and all: Hadron takes it from this image too.
# The sources image of a kernel with no patch number (7.3) is tagged 7.3, while
# KERNEL_VERSION says 7.3.0, the form `make kernelversion` prints.
FROM ${SOURCES_REPO}/linux:${KERNEL_VERSION%.0} AS linux-download

FROM ghcr.io/kairos-io/hadron-toolchain:${HADRON_TOOLCHAIN_VERSION} AS zfs-source
ARG ZFS_VERSION=2.4.5
WORKDIR /build
# The release ships a clearsigned .sha256.asc next to the tarball. Only its
# hash line is checked, which catches a truncated or corrupted download; the
# signature is not verified.
RUN curl -fL "https://github.com/openzfs/zfs/releases/download/zfs-${ZFS_VERSION}/zfs-${ZFS_VERSION}.tar.gz" -o "zfs-${ZFS_VERSION}.tar.gz" && \
    curl -fL "https://github.com/openzfs/zfs/releases/download/zfs-${ZFS_VERSION}/zfs-${ZFS_VERSION}.sha256.asc" -o zfs.sha256.asc && \
    grep -E "^[0-9a-f]{64}  zfs-${ZFS_VERSION}\.tar\.gz$" zfs.sha256.asc | sha256sum -c - && \
    tar -xf "zfs-${ZFS_VERSION}.tar.gz" && rm "zfs-${ZFS_VERSION}.tar.gz" zfs.sha256.asc && mv zfs-* zfs

# ── Kernel module ───────────────────────────────────────────────────────────
FROM ghcr.io/kairos-io/hadron-toolchain:${HADRON_TOOLCHAIN_VERSION} AS module-builder
ARG KERNEL_VERSION
ARG TARGETARCH
WORKDIR /build

# The toolchain sets a global ARCH for its own userspace builds, so the kernel
# ARCH string is passed explicitly to every kernel/module make invocation.
RUN case "${TARGETARCH}" in \
      amd64)   echo x86_64 > /karch ;; \
      arm64)   echo arm64  > /karch ;; \
      riscv64) echo riscv  > /karch ;; \
      *) echo "unsupported TARGETARCH=${TARGETARCH}" >&2; exit 1 ;; \
    esac

# The source must be the one of the toolchain's kernel. A build that passes
# HADRON_TOOLCHAIN_VERSION without the KERNEL_VERSION of that release stops
# here instead of compiling against the wrong tree.
RUN kver=$(cat /usr/share/kernel-misc/kernel-version) && \
    if [ "${kver}" != "${KERNEL_VERSION}" ]; then \
      echo "this hadron-toolchain image builds kernel ${kver}, but KERNEL_VERSION is ${KERNEL_VERSION}: pass --build-arg KERNEL_VERSION=${kver}" >&2; \
      exit 1; \
    fi

COPY --from=linux-download /sources/downloads/linux.tar.xz linux.tar.xz
RUN tar -xf linux.tar.xz && rm linux.tar.xz && mv linux-* linux
WORKDIR /build/linux
# Same as the drbd layer: the build tree uses the kernel's own configuration,
# unchanged, so the module is compiled against the structures the running
# kernel has. Module signing stays on in it: `modules_prepare` builds
# scripts/sign-file and needs no key.
RUN cp /usr/share/kernel-misc/kernel-config .config && \
    ARCH="$(cat /karch)" make -s olddefconfig && \
    ARCH="$(cat /karch)" make -s -j"$(nproc)" modules_prepare && \
    cp /usr/share/kernel-misc/Module.symvers .

COPY --from=zfs-source /build/zfs /build/zfs
WORKDIR /build/zfs
RUN ARCH="$(cat /karch)" ./configure --with-config=kernel \
      --with-linux=/build/linux --with-linux-obj=/build/linux && \
    ARCH="$(cat /karch)" make -s -j"$(nproc)" -C module

# Install, and sign when a key is given, the same way as the drbd layer, which
# explains it: the key is the build secret module-signing-key,
# MODULE_SIGNING_CERT_FPR is the sha256 of its certificate, and without a key
# the modules are installed unsigned. The kernel's modules_install signs each
# module before it compresses it, and carries on when signing an out-of-tree
# module fails, so the signer of every installed module is checked afterwards.
ARG MODULE_SIGNING_CERT_FPR=
RUN --mount=type=secret,id=module-signing-key \
    kver=$(cat /usr/share/kernel-misc/kernel-release) && \
    key=/run/secrets/module-signing-key && \
    if [ -s "${key}" ]; then \
      fpr=$(openssl x509 -in "${key}" -noout -fingerprint -sha256 | cut -d= -f2 | tr -d ':' | tr 'A-F' 'a-f') && \
      if [ "${fpr}" != "${MODULE_SIGNING_CERT_FPR}" ]; then \
        echo "the module signing key has certificate sha256 ${fpr}, but MODULE_SIGNING_CERT_FPR is '${MODULE_SIGNING_CERT_FPR}'" >&2; \
        exit 1; \
      fi && \
      serial=$(openssl x509 -in "${key}" -noout -serial | cut -d= -f2) && \
      openssl x509 -in "${key}" -outform DER -out /build/linux/certs/signing_key.x509 && \
      ARCH="$(cat /karch)" make -C module install DESTDIR=/dest INSTALL_MOD_DIR=updates KERNELRELEASE="${kver}" CONFIG_MODULE_SIG_ALL=y CONFIG_MODULE_SIG_KEY="${key}" && \
      find "/dest/lib/modules/${kver}/updates" -name '*.ko*' > /tmp/installed-modules && \
      test -s /tmp/installed-modules && \
      while read -r ko; do \
        signer=$(modinfo -F sig_key "${ko}" | tr -d ':') && \
        if [ "${signer}" != "${serial}" ]; then \
          echo "${ko} is signed by '${signer}', expected the certificate with serial ${serial}" >&2; \
          exit 1; \
        fi; \
      done < /tmp/installed-modules; \
    elif [ -n "${MODULE_SIGNING_CERT_FPR}" ]; then \
      echo "MODULE_SIGNING_CERT_FPR is set but no module-signing-key secret was passed" >&2; \
      exit 1; \
    else \
      ARCH="$(cat /karch)" make -C module install DESTDIR=/dest INSTALL_MOD_DIR=updates KERNELRELEASE="${kver}" CONFIG_MODULE_SIG_ALL=; \
    fi

# ── libtirpc (build-time only) ──────────────────────────────────────────────
# libnvpair uses XDR from Sun RPC, which musl lacks and the toolchain does not
# ship. The hadron base image already carries libtirpc.so.3, so it is
# installed into this builder for linking only and never reaches the layer:
# shipping a second copy would shadow the base's, which mount.nfs also uses.
FROM ghcr.io/kairos-io/hadron-toolchain:${HADRON_TOOLCHAIN_VERSION} AS tirpc-builder
ARG TIRPC_VERSION
ARG TIRPC_SHA256
WORKDIR /build
RUN curl -fL "https://downloads.sourceforge.net/libtirpc/libtirpc-${TIRPC_VERSION}.tar.bz2" -o tirpc.tar.bz2 && \
    echo "${TIRPC_SHA256}  tirpc.tar.bz2" | sha256sum -c - && \
    tar -xf tirpc.tar.bz2 && rm tirpc.tar.bz2 && mv libtirpc-* libtirpc
WORKDIR /build/libtirpc
# musl ships no <sys/queue.h> (Alpine takes it from bsd-compat-headers), and
# GCC 15 defaults to C23, where libtirpc's K&R prototypes no longer compile.
RUN curl -fL https://raw.githubusercontent.com/bminor/glibc/glibc-2.42/misc/sys/queue.h -o /usr/include/sys/queue.h && \
    echo "8b284031772b1ba2035d9b05b24f2cb9b23e7bd324bcccb5e3fcc57d34aafa48  /usr/include/sys/queue.h" | sha256sum -c -
RUN CFLAGS="-std=gnu17 -O2" ./configure --prefix=/usr --sysconfdir=/etc --disable-gssapi --disable-static && \
    make -s -j"$(nproc)" && make -s install

# ── Userspace tools ─────────────────────────────────────────────────────────
FROM tirpc-builder AS utils-builder
COPY --from=zfs-source /build/zfs /build/zfs
WORKDIR /build/zfs
# The toolchain has no systemd for configure to detect, so the units are
# requested explicitly; without them the pool is never imported at boot.
RUN ./configure --with-config=user --prefix=/usr --sysconfdir=/etc --localstatedir=/var \
      --with-udevdir=/usr/lib/udev --with-systemdunitdir=/usr/lib/systemd/system \
      --with-systemdpresetdir=/usr/lib/systemd/system-preset \
      --enable-systemd --disable-pyzfs --disable-sysvinit && \
    make -s -j"$(nproc)" && make -s install DESTDIR=/dest

# ── Merge + strip ───────────────────────────────────────────────────────────
FROM ghcr.io/kairos-io/hadron-toolchain:${HADRON_TOOLCHAIN_VERSION} AS merge
COPY --from=utils-builder /dest/ /dest/
# Hadron is UsrMerge: /bin, /sbin and /lib are symlinks into /usr, and a real
# directory there cannot be copied over the base image. The python tools are
# dropped because Hadron ships no python3.
RUN for d in bin sbin lib; do \
      if [ -d "/dest/$d" ] && [ ! -L "/dest/$d" ]; then \
        mkdir -p "/dest/usr/$d" && cp -a "/dest/$d/." "/dest/usr/$d/" && rm -rf "/dest/$d"; \
      fi; \
    done && \
    rm -rf /dest/usr/include /dest/usr/share/man /dest/usr/share/doc \
           /dest/usr/lib/pkgconfig /dest/usr/share/pkgconfig \
           /dest/usr/share/zfs/zfs-tests /dest/usr/share/zfs/test-runner /dest/usr/share/zfs/runfiles \
           /dest/usr/share/zfs/*.sh /dest/usr/sbin/ztest /dest/usr/bin/raidz_test \
           /dest/usr/lib/dracut /dest/usr/share/initramfs-tools \
           /dest/etc/bash_completion.d /dest/usr/share/bash-completion /dest/etc/zfs/*.example \
           /dest/var/run && \
    rm -f /dest/usr/bin/dbufstat /dest/usr/bin/zarcstat /dest/usr/bin/zarcsummary /dest/usr/bin/zilstat && \
    find /dest -name '*.a' -delete && \
    find /dest -name '*.la' -delete && \
    test -z "$(find /dest -name 'libtirpc*' -o -name netconfig -o -name bindresvport.blacklist)"

# The module goes in after the strip above, which is meant for the userspace
# tools. The image is one layer on purpose: the sysext is made from the last
# layer of the image only, so a module in a layer of its own never reaches it.
COPY --from=module-builder /dest/lib/modules/ /dest/usr/lib/modules/

# ── Final layer ─────────────────────────────────────────────────────────────
# Use as a layer on top of Hadron:
#   FROM ghcr.io/kairos-io/hadron:VERSION
#   COPY --from=ghcr.io/kairos-io/hadron-layers/zfs:TAG / /
# The consumer image is expected to run `depmod` so the module under updates/
# is indexed. Kairos keeps /etc/zfs persistent on an installed system, but in
# recovery mode and on the first boot there is no zpool.cache yet, so enabling
# zfs-import-scan.service as well imports pools in every mode. The root is
# read-only, so create pools with mountpoint=none or a mountpoint under a
# writable path.
FROM scratch AS default
COPY --from=merge /dest/ /

# ── Load test ───────────────────────────────────────────────────────────────
# The module cannot be inserted into the kernel of the machine that builds it,
# so the kernel of the Hadron release is booted under QEMU and the module is
# inserted there, see scripts/kernel-load-test/README.md. The scripts come
# from the bake context `kernel-load-test`; a build without bake passes
#   --build-context kernel-load-test=../scripts/kernel-load-test
FROM ${LOAD_TEST_IMAGE} AS load-test-busybox
# Alpine drops a package version from its repository when a newer one
# replaces it, so a pinned version stops building. The image is pinned by
# digest instead.
# hadolint ignore=DL3018
RUN apk add --no-cache busybox-static

# What a user of the layer builds: the Hadron image with the layer on top.
FROM ghcr.io/kairos-io/hadron:${HADRON_VERSION} AS load-test-image
COPY --from=default / /
COPY --from=load-test-busybox /bin/busybox.static /load-test/root/bin/busybox
# hadolint ignore=DL3022
COPY --from=kernel-load-test init /load-test/root/init
# hadolint ignore=DL3022
COPY --from=kernel-load-test prepare.sh /load-test/prepare.sh
RUN sh /load-test/prepare.sh zfs

# QEMU runs on the machine that builds, whatever the target architecture.
FROM --platform=${BUILDPLATFORM} ${LOAD_TEST_IMAGE} AS load-test
ARG ZFS_VERSION=2.4.5
ARG TARGETARCH
# hadolint ignore=DL3018
RUN apk add --no-cache qemu-system-x86_64 qemu-system-aarch64
WORKDIR /load-test
COPY --from=load-test-image /load-test/out/ ./
# hadolint ignore=DL3022
COPY --from=kernel-load-test boot.sh ./
RUN sh boot.sh "${TARGETARCH}" "zfs=${ZFS_VERSION}"

# Smoke-test on the Hadron base image rather than the toolchain: the toolchain
# lacks libucontext, which the base image's libudev needs, so zpool and zfs
# only run here. The load test above covers the kernel side, on the kernel of
# this base image, so HADRON_TOOLCHAIN_VERSION and HADRON_VERSION have to name
# the same release; docker-bake.hcl sets both from one kernels.yaml entry.
# The static checks below keep the module's kernel from the layer, and skip
# the dependency check when the base runs another kernel, which the load test
# has refused by then.
#
# KERNEL_VERSION is the kernel docker-bake.hcl labels and tags this build with.
# The module must have been built for it, so a KERNELS entry that names the
# wrong Hadron release fails here.
FROM ghcr.io/kairos-io/hadron:${HADRON_VERSION} AS test
ARG KERNEL_VERSION
COPY --from=default /usr/lib/modules/ /tmp/layer-modules/
COPY --from=default / /
COPY --from=load-test /load-test/result /tmp/load-test-result
RUN set -eux; \
    cat /tmp/load-test-result; \
    kver=$(ls /tmp/layer-modules); \
    if [ -n "${KERNEL_VERSION}" ]; then \
      case "${kver}" in "${KERNEL_VERSION}"|"${KERNEL_VERSION}"[-+]*) ;; *) echo "module built for ${kver}, expected kernel ${KERNEL_VERSION}" >&2; exit 1 ;; esac; \
    fi; \
    ko=$(find "/usr/lib/modules/${kver}/updates" \( -name 'zfs.ko' -o -name 'zfs.ko.*' \) | head -1); \
    test -n "${ko}"; \
    modinfo "${ko}" | grep -q "^vermagic: *${kver} "; \
    if [ -d "/usr/lib/modules/${kver}/kernel" ]; then \
      depmod "${kver}"; \
      modprobe --dry-run --set-version "${kver}" zfs; \
    else \
      echo "base image kernel is $(ls /usr/lib/modules | grep -vx "${kver}"), layer built for ${kver}: skipping depmod/modprobe"; \
    fi; \
    zfs version 2>&1 | grep -q 'ZFS modules cannot be auto-loaded'; \
    zpool version 2>&1 | grep -q 'ZFS modules cannot be auto-loaded'; \
    for b in mount.zfs zed zdb; do command -v "$b"; done; \
    test -f /usr/lib/systemd/system/zfs-import-scan.service; \
    test -f /usr/lib/udev/rules.d/60-zvol.rules
