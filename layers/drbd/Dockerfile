# DRBD 9 out-of-tree kernel module + drbd-utils, packaged as a Hadron layer.
#
# DRBD 9 (from LINBIT) is distributed out-of-tree only. Compared to the in-tree
# DRBD 8 the kernel ships, it adds multi-node replication and quorum, which
# LINSTOR/Piraeus require. Because it is an *update* to a module that also
# exists in-tree, it is installed under
#     /usr/lib/modules/$(KERNELRELEASE)/updates/
# so depmod resolves it ahead of the in-tree kernel/ copy.
# (Hadron uses UsrMerge: /lib is a symlink to usr/lib.)
#
# A kernel module is tied to the exact kernel it is built against, so three
# build arguments name one Hadron release and must agree:
#   HADRON_TOOLCHAIN_VERSION  the hadron-toolchain image the module is built in
#   HADRON_VERSION            the hadron image the module is tested on
#   KERNEL_VERSION            the kernel of that release
# In this repository's CI docker-bake.hcl supplies them from kernels.yaml. The
# defaults are for a standalone build and are not kept current.
#
# The module is built against the default Hadron kernel, the one the hadron
# image and the hadron-toolchain image carry. The hadron-cloud kernel has the
# same release string and another configuration, and refuses this module.
#
# DRBD_VERSION stays the first *_VERSION argument with a default: the image is
# tagged with it (scripts/layer-matrix.rb).
ARG DRBD_VERSION=9.3.5
ARG DRBD_SHA256=9153b96feb3c9e47ad3de31c2eb0f8b5f6ae0486ff6fcad55a3738cb75831ea1
ARG DRBD_UTILS_VERSION=9.36.2
ARG DRBD_UTILS_SHA256=74142a5886f98b0d07c8c24addca834ecac898af5b65bd68dfef71d4dabe1352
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

# ── Kernel module ───────────────────────────────────────────────────────────
# The toolchain image ships the kernel .config, Module.symvers and the release
# strings under /usr/share/kernel-misc, but not the kernel source tree. Take
# the matching kernel source and run `modules_prepare` so the out-of-tree DRBD
# module can be compiled against it (the same approach Hadron uses for its own
# out-of-tree module examples).
FROM ghcr.io/kairos-io/hadron-toolchain:${HADRON_TOOLCHAIN_VERSION} AS module-builder
ARG DRBD_VERSION=9.3.5
ARG DRBD_SHA256=9153b96feb3c9e47ad3de31c2eb0f8b5f6ae0486ff6fcad55a3738cb75831ea1
ARG KERNEL_VERSION
ARG TARGETARCH
WORKDIR /build

# Kernel ARCH string used by kbuild and by DRBD's Makefile. The toolchain sets a
# global ARCH env for its own userspace builds, so we always pass this value
# explicitly to the kernel/DRBD make invocations below.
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

# Prepare a build tree for the exact kernel shipped by the toolchain/base image.
COPY --from=linux-download /sources/downloads/linux.tar.xz linux.tar.xz
RUN tar -xf linux.tar.xz && rm linux.tar.xz && mv linux-* linux
WORKDIR /build/linux
# The build tree uses the kernel's own configuration, unchanged, so the module
# is compiled against the structures the running kernel has. Module signing
# stays on in it: `modules_prepare` builds scripts/sign-file and needs no key.
# LOCALVERSION is kept as-is so the vermagic release string matches the
# running kernel.
RUN cp /usr/share/kernel-misc/kernel-config .config && \
    ARCH="$(cat /karch)" make -s olddefconfig && \
    ARCH="$(cat /karch)" make -s -j"$(nproc)" modules_prepare && \
    cp /usr/share/kernel-misc/Module.symvers .

# Build the DRBD 9 module from the LINBIT release tarball. The release tarball
# ships the pre-generated compat sources; the GitHub archive would additionally
# require coccinelle (spatch) at build time. LINBIT publishes no checksum next
# to the tarball, so the one here was taken when the version was pinned and
# updatecli.d/drbd.yaml moves it together with DRBD_VERSION.
WORKDIR /build
RUN curl -fL "https://pkg.linbit.com/downloads/drbd/9/drbd-${DRBD_VERSION}.tar.gz" -o drbd.tar.gz && \
    echo "${DRBD_SHA256}  drbd.tar.gz" | sha256sum -c -
RUN tar -xf drbd.tar.gz && rm drbd.tar.gz && mv drbd-*/ drbd
WORKDIR /build/drbd
# Mirror the toolchain's default CFLAGS/LDFLAGS but drop `-flto=auto`. Kbuild
# ignores CFLAGS for kernel objects (uses KCFLAGS), but DRBD's top-level
# Makefile builds a small buildtag helper with $(CC) $(CFLAGS), and LTO for a
# one-shot helper is fragile.
ENV CFLAGS="-Os -pipe -fomit-frame-pointer -fno-unroll-loops -fno-asynchronous-unwind-tables -ffunction-sections -fdata-sections"
ENV LDFLAGS="-Wl,--gc-sections -Wl,--as-needed"
RUN kver=$(cat /usr/share/kernel-misc/kernel-release) && \
    ARCH="$(cat /karch)" make -j"$(nproc)" KDIR=/build/linux KVER="${kver}"

# Install, and sign when a key is given.
#
# A Hadron kernel loads an unsigned module only while it does not enforce
# module signatures. Under Secure Boot it does enforce them
# (CONFIG_IMA_ARCH_POLICY), and then it loads a module only when it is signed
# with a key the kernel trusts: the one Hadron signs its own modules with, see
# files/kernel/module-signing/README.md at the root of this repository.
#
# The key is the BuildKit secret module-signing-key, one PEM with the key and
# its certificate. A secret is not part of the cache key, so
# MODULE_SIGNING_CERT_FPR, the sha256 of the certificate, is: a module signed
# with one key is never taken from the cache for a build that asks for
# another, and the key that was passed must have this fingerprint. The key is
# read where BuildKit mounts it and is copied nowhere. Without a key the
# module is installed unsigned.
#
# DRBD's Makefile passes INSTALL_MOD_DIR=updates to the kernel's
# modules_install, so every module lands under lib/modules/${kver}/updates/
# directly, and modules_install signs each one before it compresses it. It
# carries on when signing an out-of-tree module fails, so the signer of every
# installed module is checked afterwards.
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
      ARCH="$(cat /karch)" make install DESTDIR=/dest KDIR=/build/linux KVER="${kver}" CONFIG_MODULE_SIG_ALL=y CONFIG_MODULE_SIG_KEY="${key}" && \
      for ko in "/dest/lib/modules/${kver}"/updates/*.ko*; do \
        signer=$(modinfo -F sig_key "${ko}" | tr -d ':') && \
        if [ "${signer}" != "${serial}" ]; then \
          echo "${ko} is signed by '${signer}', expected the certificate with serial ${serial}" >&2; \
          exit 1; \
        fi; \
      done; \
    elif [ -n "${MODULE_SIGNING_CERT_FPR}" ]; then \
      echo "MODULE_SIGNING_CERT_FPR is set but no module-signing-key secret was passed" >&2; \
      exit 1; \
    else \
      ARCH="$(cat /karch)" make install DESTDIR=/dest KDIR=/build/linux KVER="${kver}" CONFIG_MODULE_SIG_ALL=; \
    fi

# ── Userspace tools ─────────────────────────────────────────────────────────
# drbdadm / drbdsetup / drbdmeta for managing the DRBD 9 module. The LINBIT
# release tarball ships a pre-generated ./configure.
FROM ghcr.io/kairos-io/hadron-toolchain:${HADRON_TOOLCHAIN_VERSION} AS utils-builder
ARG DRBD_UTILS_VERSION=9.36.2
ARG DRBD_UTILS_SHA256=74142a5886f98b0d07c8c24addca834ecac898af5b65bd68dfef71d4dabe1352
WORKDIR /build
RUN curl -fL "https://pkg.linbit.com/downloads/drbd/utils/drbd-utils-${DRBD_UTILS_VERSION}.tar.gz" -o drbd-utils.tar.gz && \
    echo "${DRBD_UTILS_SHA256}  drbd-utils.tar.gz" | sha256sum -c -
RUN tar -xf drbd-utils.tar.gz && rm drbd-utils.tar.gz && mv drbd-utils-* drbd-utils
WORKDIR /build/drbd-utils
# Only the DRBD 9 tooling is needed; drop legacy 8.3/8.4 support, docs and the
# cluster-manager integrations to keep the layer small.
RUN ./configure --prefix=/usr --localstatedir=/var --sysconfdir=/etc \
      --without-manual \
      --without-83support --without-84support \
      --with-systemdsystemunitdir=/usr/lib/systemd/system \
      --with-tmpfilesdir=/usr/lib/tmpfiles.d \
      --without-heartbeat --without-pacemaker --without-rgmanager --without-bashcompletion
RUN make -s -j"$(nproc)"
RUN make -s -j"$(nproc)" install DESTDIR=/dest
RUN rm -rf /dest/usr/share/man && \
    # Hadron uses UsrMerge: /var/run is a symlink to /run in the base image.
    # drbd-utils installs /var/run/drbd/ as a real directory, which would
    # cause "cannot copy to non-directory" when overlaying this layer.
    # The --with-tmpfilesdir=/usr/lib/tmpfiles.d flag above installs a
    # tmpfiles.d config that re-creates the runtime directory at boot instead.
    rm -rf /dest/var/run

# ── Merge ───────────────────────────────────────────────────────────────────
# The module and the userspace tools in one directory, so the final image has a
# single layer. The sysext is made from the last layer of the image only, so a
# module in a layer of its own never reaches it.
FROM ghcr.io/kairos-io/hadron-toolchain:${HADRON_TOOLCHAIN_VERSION} AS merge
COPY --from=module-builder /dest/lib/modules/ /dest/usr/lib/modules/
COPY --from=utils-builder  /dest/             /dest/

# Final layer: the out-of-tree DRBD 9 module (in updates/) and the drbd-utils
# userspace tools. Use as a layer on top of the Hadron release it was built
# for, and check the result, see "Kernel-module layers" in the README:
#   FROM ghcr.io/kairos-io/hadron:VERSION
#   COPY --from=ghcr.io/kairos-io/hadron-layers/drbd:TAG / /
#   RUN depmod "$(cat /boot/kernel-release)" && \
#       modinfo -k "$(cat /boot/kernel-release)" -F version drbd | grep -q '^9\.'
# Without the depmod, or with a layer built for another kernel, modprobe loads
# the in-tree DRBD 8 and reports no error.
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
RUN sh /load-test/prepare.sh drbd drbd_transport_tcp

# QEMU runs on the machine that builds, whatever the target architecture.
FROM --platform=${BUILDPLATFORM} ${LOAD_TEST_IMAGE} AS load-test
ARG DRBD_VERSION=9.3.5
ARG TARGETARCH
# hadolint ignore=DL3018
RUN apk add --no-cache qemu-system-x86_64 qemu-system-aarch64
WORKDIR /load-test
COPY --from=load-test-image /load-test/out/ ./
# hadolint ignore=DL3022
COPY --from=kernel-load-test boot.sh ./
RUN sh boot.sh "${TARGETARCH}" "drbd=${DRBD_VERSION}"

# Test the built layer on the Hadron image of the same release, the way it is
# used. Any RUN failure here fails the build and gates the release step in CI.
# The load test above covers the kernel side. This stage checks the labels
# against the content, and the userspace tools: only `drbdadm --version` is
# invoked (it's standalone); `drbdsetup`/`drbdmeta --version` probe the host
# kernel for a running drbd module and fail on non-Hadron CI kernels, so those
# are verified by presence + executable bit instead.
FROM ghcr.io/kairos-io/hadron:${HADRON_VERSION} AS test
# KERNEL_VERSION is the kernel docker-bake.hcl labels and tags this build with.
# The module must have been built for that kernel, so a KERNELS entry that
# names the wrong Hadron release fails here instead of publishing a mislabelled
# image.
ARG DRBD_VERSION=9.3.5
ARG KERNEL_VERSION
COPY --from=default / /
COPY --from=load-test /load-test/result /tmp/load-test-result
RUN set -eux; \
    kver=$(cat /boot/kernel-release); \
    case "${kver}" in "${KERNEL_VERSION}"|"${KERNEL_VERSION}"[-+]*) ;; *) echo "this Hadron image runs ${kver}, expected kernel ${KERNEL_VERSION}" >&2; exit 1 ;; esac; \
    depmod "${kver}"; \
    test "$(modinfo -k "${kver}" -F version drbd)" = "${DRBD_VERSION}"; \
    modinfo -k "${kver}" -F vermagic drbd | grep -q "^${kver} "; \
    modinfo -k "${kver}" -F filename drbd | grep -q "/updates/"; \
    drbdadm --version | grep -qi 'DRBDADM_VERSION='; \
    command -v drbdsetup >/dev/null && [ -x "$(command -v drbdsetup)" ]; \
    command -v drbdmeta  >/dev/null && [ -x "$(command -v drbdmeta)"  ]; \
    cat /tmp/load-test-result
