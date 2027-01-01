## This is Dockerfile, that at the end of the process it builds a 
## small LFS system, starting from Alpine Linux.
## It uses mussel to build the system.
ARG HADRON_CROSS=native
ARG BOOTLOADER=grub
ARG KERNEL_TYPE=default
ARG VERSION=0.0.1
## SBAT distro-version string baked into the systemd-boot/stub EFI .sbat metadata.
## Intentionally STABLE and decoupled from the per-commit build VERSION so the
## (expensive) systemd compile stage stays cache-valid across commits. The SBAT
## *generation* (the revocation counter that actually gates boot) is a separate
## field that defaults to 1; bump SBAT_DISTRO_VERSION manually only on a
## security-relevant SBAT revocation.
ARG SBAT_DISTRO_VERSION=1
ARG JOBS=16
## Optional load cap passed to make -l. Empty by default: the flag is omitted
## entirely rather than passed bare, because GNU make reads a bare -l as
## *removing* any load limit. Set `make build-hadron MAX_LOAD=32` to cap, or
## --build-arg MAX_LOAD=32 on a direct docker build.
ARG MAX_LOAD=
ARG FIPS="no-fips"
ARG TARGETARCH
ARG CFLAGS
ARG ARCH
## GNU mirror fallback list - tried in order for all GNU FTP package downloads.
## Override any of these if a mirror is consistently unavailable in your region.
ARG GNU_MIRROR_1=https://ftpmirror.gnu.org
ARG GNU_MIRROR_2=https://ftp.gnu.org/gnu
ARG GNU_MIRROR_3=https://mirror.netcologne.de/gnu

## Registry and namespace holding the pre-downloaded package sources.
## Every source stage below pulls `${SOURCES_REPO}/<pkg>:${<pkg>_VERSION}`.
## Override it to build against a mirror or a private copy of the cache:
##   docker build --build-arg SOURCES_REPO=my.registry/team/hadron-sources .
## The cache is a plain OCI registry: the populate-sources workflow publishes
## to the same path, so a mirror only has to hold the same tags.
ARG SOURCES_REPO=ghcr.io/kairos-io/hadron-sources

## Cached-package versions.
## Single source of truth for the versions this project builds against.
## Each ${<name>_VERSION} in the FROM lines below expands to the default here.
## sources.yaml carries the matching urls + sha256 + filename metadata, keyed by version_arg.
## To bump a package: change the ARG default here AND update the sha256 in sources.yaml.
ARG ACL_VERSION=2.4.0
ARG APORTS_VERSION=3.24.3
ARG ARGP_STANDALONE_VERSION=1.5.0
ARG ATTR_VERSION=2.6.0
ARG AUDIT_VERSION=4.2.2
ARG AUTOCONF_VERSION=2.73
ARG AUTOMAKE_VERSION=1.20
ARG BASH_VERSION=5.3
ARG BC_VERSION=7.1.0
ARG BINUTILS_VERSION=2.47
ARG BISON_VERSION=3.8.2
ARG BUSYBOX_VERSION=1.38.0
ARG CA_CERTIFICATES_VERSION=20261020
ARG CIFS_UTILS_VERSION=7.9
ARG CMAKE_VERSION=4.5.2
ARG CONNTRACK_TOOLS_VERSION=1.4.9
ARG COREUTILS_VERSION=9.13
ARG CRACKLIB_VERSION=2.10.4
ARG CRYPTSETUP_VERSION=2.8.9
ARG CURL_VERSION=8.24.0
ARG DBUS_VERSION=1.16.6
ARG DIFFUTILS_VERSION=3.12
ARG DOSFSTOOLS_VERSION=4.2
ARG DRACUT_VERSION=113
ARG DWARVES_VERSION=1.32
ARG E2FSPROGS_VERSION=1.47.4
ARG ELFUTILS_VERSION=0.197
ARG EXPAT_VERSION=2.11.0
ARG FINDUTILS_VERSION=4.11.0
ARG FLEX_VERSION=2.7.27
ARG FREETYPE_VERSION=2.15.0
ARG GAWK_VERSION=5.4.2
ARG GCC_VERSION=15.3.0
ARG GDB_VERSION=18.1
ARG GLIB_VERSION=2.90.3
ARG GMP_VERSION=6.3.0
ARG GPERF_VERSION=3.3
ARG GREP_VERSION=3.12
ARG GRUB_VERSION=2.14
ARG GZIP_VERSION=1.15
ARG IPROUTE2_VERSION=7.4.0
ARG IPTABLES_VERSION=1.8.13
ARG JSONC_VERSION=0.19
ARG KBD_VERSION=2.10.0
ARG KEYUTILS_VERSION=1.6.3
ARG KMOD_VERSION=34.4
ARG LESS_VERSION=710
ARG LIBAIO_VERSION=0.3.113
ARG LIBBPF_VERSION=1.8.0
ARG LIBCAP_VERSION=2.78
ARG LIBELF_VERSION=0.197
ARG LIBEVENT_VERSION=2.1.13
ARG LIBFFI_VERSION=3.8.3
ARG ICONV_VERSION=1.19
ARG LIBKCAPI_VERSION=1.5.1
ARG LIBMNL_VERSION=1.0.5
ARG LIBNETFILTER_CONNTRACK_VERSION=1.1.1
ARG LIBNETFILTER_CTHELPER_VERSION=1.0.1
ARG LIBNETFILTER_CTTIMEOUT_VERSION=1.0.1
ARG LIBNETFILTER_QUEUE_VERSION=1.0.5
ARG LIBNFNETLINK_VERSION=1.0.2
ARG LIBNFTNL_VERSION=1.3.2
ARG LIBNL_VERSION=3.12.0
ARG LIBPWQUALITY_VERSION=1.5.0
ARG SECCOMP_VERSION=2.6.2
ARG LIBTIRPC_VERSION=1.3.8
ARG LIBTOOL_VERSION=2.5.4
ARG LIBUCONTEXT_VERSION=1.5.2
ARG LIBXML2_VERSION=2.15.4
ARG KERNEL_VERSION=7.4
ARG LVM2_VERSION=2.03.44
ARG LZ4_VERSION=1.12.0
ARG M4_VERSION=1.4.21
ARG MAKE_VERSION=4.4.1
ARG MPC_VERSION=1.4.1
ARG MPFR_VERSION=4.2.2
ARG MSPACK_VERSION=1.12
ARG MULTIPATH_TOOLS_VERSION=0.15.1
ARG MUSL_VERSION=1.2.6
ARG FTS_VERSION=1.2.7
ARG MUSL_OBSTACK_VERSION=1.2.3
ARG MUSL_TOOLCHAIN_VERSION=1.2.5
ARG NCURSES_VERSION=6.6
ARG NFS_UTILS_VERSION=3.2.1
ARG NFTABLES_VERSION=1.1.7
ARG OPENVM_TOOLS_VERSION=13.1.10
ARG OPEN_SCSI_VERSION=2.1.13
ARG OPENSSH_VERSION=10.7p2
ARG OPENSSL_VERSION=3.6.5
ARG OPENSSL_FIPS_VERSION=3.5.9
ARG PAM_VERSION=1.7.4
ARG PARTED_VERSION=3.8
ARG PATCH_VERSION=2.8.1
ARG PAX_UTILS_VERSION=1.3.11
ARG PCRE2_VERSION=10.50
ARG PERL_VERSION=5.44.0
ARG PKGCONFIG_VERSION=3.0.11
ARG POPT_VERSION=1.19
ARG PROCPS_NG_VERSION=4.0.8
ARG PYTHON_VERSION=3.15.3
ARG QEMU_AGENT_VERSION=11.2.0
ARG READLINE_VERSION=8.3
ARG RSYNC_VERSION=3.5.2
ARG SHADOW_VERSION=4.21.1
ARG SHIM_VERSION=16.1
ARG SQLITE3_VERSION=3.55.0
ARG STRACE_VERSION=7.4
ARG SUDO_VERSION=1.9.17p2
ARG SYSTEMD_VERSION=263
ARG TALLOC_VERSION=2.6.0
ARG TPM2_TSS_VERSION=4.2.3
ARG TZCODE_VERSION=2026f
ARG TZDATA_VERSION=2026f
ARG UNIFONT_VERSION=18.0.02
ARG URCU_VERSION=0.15.7
ARG UTIL_LINUX_VERSION=2.42.4
ARG WIREGUARD_TOOLS_VERSION=1.0.20260223
ARG WIRELESS_REGDB_VERSION=2026.09.03
ARG XXHASH_VERSION=0.8.4
ARG XZUTILS_VERSION=5.8.5
ARG ZLIB_VERSION=1.4
ARG ZSTD_VERSION=1.6.0

# Base image with build tools
# Use sha. Otherwise the tag can get updated and break reproducibility and force rebuilds for apparent no reason
FROM alpine:3.25.1@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e AS alpine-base
RUN apk update && \
    apk add --no-cache git bash wget bash perl build-base make patch busybox-static \
    curl m4 xz texinfo bison gawk gzip zstd-dev coreutils bzip2 tar rsync \
    git coreutils findutils pax-utils binutils

# Base download target with some preparation common to all downloads.
FROM alpine-base AS sources-downloader-base
## Re-declare global GNU mirror ARGs and export as ENV so all child download
## stages inherit them without needing to redeclare ARG in each stage.
ARG GNU_MIRROR_1
ARG GNU_MIRROR_2
ARG GNU_MIRROR_3
ENV GNU_MIRROR_1=${GNU_MIRROR_1} \
    GNU_MIRROR_2=${GNU_MIRROR_2} \
    GNU_MIRROR_3=${GNU_MIRROR_3}
RUN mkdir -p /sources/downloads
WORKDIR /sources/downloads

# The tarball mussel itself needs for its cross-toolchain build (see
# stage0 below), cached the same way every other source in this
# Dockerfile is -- so mussel never has to fetch musl.libc.org directly.
FROM ${SOURCES_REPO}/musl-toolchain:${MUSL_TOOLCHAIN_VERSION} AS musl-toolchain-download

FROM alpine-base AS stage0

########################################################
#
# Stage 0 - building the cross-compiler
#
########################################################

ARG VENDOR="hadron"
ENV VENDOR=${VENDOR}
ARG ARCH="x86-64"
ENV ARCH=${ARCH}
ARG BUILD_ARCH="x86_64"
ENV BUILD_ARCH=${BUILD_ARCH}
ARG JOBS
ARG MAX_LOAD
ENV JOBS=${JOBS}
ARG MUSSEL_VERSION="687d2f5e4d679487209cd9b4bd75091a20cae357"
ENV MUSSEL_VERSION=${MUSSEL_VERSION}

# Validate that the arches are correct
RUN if [ "${ARCH}" = "x86-64" ] && [ "${BUILD_ARCH}" != "x86_64" ]; then echo "For ARCH x86-64, BUILD_ARCH must be x86_64"; exit 1; fi
RUN if [ "${ARCH}" = "aarch64" ] && [ "${BUILD_ARCH}" != "aarch64" ]; then echo "For ARCH aarch64, BUILD_ARCH must be aarch64"; exit 1; fi
RUN if [ "${ARCH}" = "riscv64" ] && [ "${BUILD_ARCH}" != "riscv64" ]; then echo "For ARCH riscv64, BUILD_ARCH must be riscv64"; exit 1; fi

RUN git clone https://github.com/firasuke/mussel.git && cd mussel && git checkout ${MUSSEL_VERSION} -b build

# mussel's mpackage() only fetches a package if its tarball isn't
# already present at sources/<name>/<name>-<version>.<ext> -- confirmed
# from mussel's own source, not assumed. Pre-staging musl here at that
# exact path means mussel skips the network fetch for it entirely,
# instead of hitting musl.libc.org directly with no fallback (the actual
# cause of stage0 failing -- musl.libc.org itself was unreachable, this
# has nothing to do with riscv64). mussel's own musl_sum checksum still
# runs against this file, unchanged from what every prior successful
# build already verified.
RUN mkdir -p mussel/sources/musl
COPY --from=musl-toolchain-download /sources/downloads/musl-toolchain.tar.gz mussel/sources/musl/musl-1.2.5.tar.gz

# mussel's script fetches binutils/gcc/gmp/mpc/mpfr from
# ftpmirror.gnu.org, which is GNU's mirror-selecting rotator. That
# rotator has been intermittently redirecting to mirror nodes that
# serve a 166-byte HTML error page instead of the tarball, tripping
# mussel's sha256 check and failing the whole toolchain build. The
# pinned checksums in mussel are the canonical GNU release hashes,
# so any healthy mirror carrying the same file passes. Redirect to
# a specific stable mirror (mirror.netcologne.de/gnu) that has been
# consistently serving the correct bytes. URL layouts happen to
# match: ftpmirror.gnu.org/binutils/... maps to
# mirror.netcologne.de/gnu/binutils/... at the same paths.
RUN sed -i 's|https://ftpmirror\.gnu\.org|https://mirror.netcologne.de/gnu|g' mussel/mussel
RUN cd mussel && ./mussel ${ARCH} -k -l -o -p -s -T ${VENDOR}

ENV PATH=/mussel/toolchain/bin/:$PATH
ENV LC_ALL=POSIX
ENV TARGET=${BUILD_ARCH}-${VENDOR}-linux-musl
ENV BUILD=${BUILD_ARCH}-pc-linux-musl


# HADRON_CROSS=cross (riscv64 only) builds the stage0 toolchain natively on the build host
FROM --platform=$BUILDPLATFORM alpine:3.25.1@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e AS alpine-build
RUN apk update && \
    apk add --no-cache git bash wget bash perl build-base make patch busybox-static \
    curl m4 xz texinfo bison gawk gzip zstd-dev coreutils bzip2 tar rsync \
    git coreutils findutils pax-utils binutils

FROM alpine-build AS stage0build-cross

########################################################
#
# Stage 0 - building the cross-compiler
#
########################################################

ARG VENDOR="hadron"
ENV VENDOR=${VENDOR}
ARG ARCH="x86-64"
ENV ARCH=${ARCH}
ARG BUILD_ARCH="x86_64"
ENV BUILD_ARCH=${BUILD_ARCH}
ARG JOBS
ARG MAX_LOAD
ENV JOBS=${JOBS}
ARG MUSSEL_VERSION="687d2f5e4d679487209cd9b4bd75091a20cae357"
ENV MUSSEL_VERSION=${MUSSEL_VERSION}

# Validate that the arches are correct
RUN if [ "${ARCH}" = "x86-64" ] && [ "${BUILD_ARCH}" != "x86_64" ]; then echo "For ARCH x86-64, BUILD_ARCH must be x86_64"; exit 1; fi
RUN if [ "${ARCH}" = "aarch64" ] && [ "${BUILD_ARCH}" != "aarch64" ]; then echo "For ARCH aarch64, BUILD_ARCH must be aarch64"; exit 1; fi
RUN if [ "${ARCH}" = "riscv64" ] && [ "${BUILD_ARCH}" != "riscv64" ]; then echo "For ARCH riscv64, BUILD_ARCH must be riscv64"; exit 1; fi

RUN git clone https://github.com/firasuke/mussel.git && cd mussel && git checkout ${MUSSEL_VERSION} -b build

# mussel's mpackage() only fetches a package if its tarball isn't
# already present at sources/<name>/<name>-<version>.<ext> -- confirmed
# from mussel's own source, not assumed. Pre-staging musl here at that
# exact path means mussel skips the network fetch for it entirely,
# instead of hitting musl.libc.org directly with no fallback (the actual
# cause of stage0 failing -- musl.libc.org itself was unreachable, this
# has nothing to do with riscv64). mussel's own musl_sum checksum still
# runs against this file, unchanged from what every prior successful
# build already verified.
RUN mkdir -p mussel/sources/musl
COPY --from=musl-toolchain-download /sources/downloads/musl-toolchain.tar.gz mussel/sources/musl/musl-1.2.5.tar.gz

# mussel's script fetches binutils/gcc/gmp/mpc/mpfr from
# ftpmirror.gnu.org, which is GNU's mirror-selecting rotator. That
# rotator has been intermittently redirecting to mirror nodes that
# serve a 166-byte HTML error page instead of the tarball, tripping
# mussel's sha256 check and failing the whole toolchain build. The
# pinned checksums in mussel are the canonical GNU release hashes,
# so any healthy mirror carrying the same file passes. Redirect to
# a specific stable mirror (mirror.netcologne.de/gnu) that has been
# consistently serving the correct bytes. URL layouts happen to
# match: ftpmirror.gnu.org/binutils/... maps to
# mirror.netcologne.de/gnu/binutils/... at the same paths.
RUN sed -i 's|https://ftpmirror\.gnu\.org|https://mirror.netcologne.de/gnu|g' mussel/mussel
RUN cd mussel && ./mussel ${ARCH} -k -l -o -p -s -T ${VENDOR}

ENV PATH=/mussel/toolchain/bin/:$PATH
ENV LC_ALL=POSIX
ENV TARGET=${BUILD_ARCH}-${VENDOR}-linux-musl
ENV BUILD=x86_64-pc-linux-musl
ENV HADRON_BUILD=x86_64-pc-linux-musl


FROM stage0 AS stage0build-native
FROM stage0 AS stage0files-native
# file-only stages need no toolchain, so they must not pull in the emulated mussel build
FROM alpine-base AS stage0files-cross
ENV LC_ALL=POSIX
FROM stage0build-${HADRON_CROSS} AS stage0build
FROM stage0files-${HADRON_CROSS} AS stage0files

### This stages below are used to download the sources for the packages
FROM ${SOURCES_REPO}/curl:${CURL_VERSION} AS curl-download
FROM ${SOURCES_REPO}/rsync:${RSYNC_VERSION} AS rsync-download
FROM ${SOURCES_REPO}/xxhash:${XXHASH_VERSION} AS xxhash-download
FROM ${SOURCES_REPO}/zstd:${ZSTD_VERSION} AS zstd-download
FROM ${SOURCES_REPO}/lz4:${LZ4_VERSION} AS lz4-download
FROM ${SOURCES_REPO}/zlib:${ZLIB_VERSION} AS zlib-download
FROM ${SOURCES_REPO}/acl:${ACL_VERSION} AS acl-download
FROM ${SOURCES_REPO}/attr:${ATTR_VERSION} AS attr-download
FROM ${SOURCES_REPO}/audit:${AUDIT_VERSION} AS audit-download
FROM ${SOURCES_REPO}/gawk:${GAWK_VERSION} AS gawk-download
FROM ${SOURCES_REPO}/ca-certificates:${CA_CERTIFICATES_VERSION} AS ca-certificates-download
FROM ${SOURCES_REPO}/systemd:${SYSTEMD_VERSION} AS systemd-download
FROM ${SOURCES_REPO}/libcap:${LIBCAP_VERSION} AS libcap-download

FROM ${SOURCES_REPO}/util-linux:${UTIL_LINUX_VERSION} AS util-linux-download
FROM ${SOURCES_REPO}/python:${PYTHON_VERSION} AS python-download
FROM ${SOURCES_REPO}/sqlite3:${SQLITE3_VERSION} AS sqlite3-download
FROM ${SOURCES_REPO}/openssl:${OPENSSL_VERSION} AS openssl-download
FROM ${SOURCES_REPO}/openssl-fips:${OPENSSL_FIPS_VERSION} AS openssl-fips-download
FROM ${SOURCES_REPO}/openssh:${OPENSSH_VERSION} AS openssh-download
FROM ${SOURCES_REPO}/pkgconf:${PKGCONFIG_VERSION} AS pkgconf-download
FROM ${SOURCES_REPO}/dbus:${DBUS_VERSION} AS dbus-download
FROM ${SOURCES_REPO}/expat:${EXPAT_VERSION} AS expat-download
FROM ${SOURCES_REPO}/libseccomp:${SECCOMP_VERSION} AS libseccomp-download
FROM ${SOURCES_REPO}/strace:${STRACE_VERSION} AS strace-download
FROM ${SOURCES_REPO}/less:${LESS_VERSION} AS less-download
FROM ${SOURCES_REPO}/ncurses:${NCURSES_VERSION} AS ncurses-download
FROM ${SOURCES_REPO}/kbd:${KBD_VERSION} AS kbd-download
FROM ${SOURCES_REPO}/iptables:${IPTABLES_VERSION} AS iptables-download
FROM ${SOURCES_REPO}/libmnl:${LIBMNL_VERSION} AS libmnl-download
FROM ${SOURCES_REPO}/libnftnl:${LIBNFTNL_VERSION} AS libnftnl-download
FROM ${SOURCES_REPO}/nftables:${NFTABLES_VERSION} AS nftables-download
FROM ${SOURCES_REPO}/wireguard-tools:${WIREGUARD_TOOLS_VERSION} AS wireguard-tools-download
FROM ${SOURCES_REPO}/talloc:${TALLOC_VERSION} AS talloc-download
FROM ${SOURCES_REPO}/cifs-utils:${CIFS_UTILS_VERSION} AS cifs-utils-download
FROM ${SOURCES_REPO}/iproute2:${IPROUTE2_VERSION} AS iproute2-download
FROM ${SOURCES_REPO}/libnfnetlink:${LIBNFNETLINK_VERSION} AS libnfnetlink-download
FROM ${SOURCES_REPO}/libnetfilter_conntrack:${LIBNETFILTER_CONNTRACK_VERSION} AS libnetfilter_conntrack-download
FROM ${SOURCES_REPO}/libnetfilter_cttimeout:${LIBNETFILTER_CTTIMEOUT_VERSION} AS libnetfilter_cttimeout-download
FROM ${SOURCES_REPO}/libnetfilter_cthelper:${LIBNETFILTER_CTHELPER_VERSION} AS libnetfilter_cthelper-download
FROM ${SOURCES_REPO}/libnetfilter_queue:${LIBNETFILTER_QUEUE_VERSION} AS libnetfilter_queue-download
FROM ${SOURCES_REPO}/conntrack-tools:${CONNTRACK_TOOLS_VERSION} AS conntrack-tools-download
FROM ${SOURCES_REPO}/procps-ng:${PROCPS_NG_VERSION} AS procps-ng-download
FROM ${SOURCES_REPO}/linux:${KERNEL_VERSION} AS linux-download
FROM ${SOURCES_REPO}/flex:${FLEX_VERSION} AS flex-download
FROM ${SOURCES_REPO}/bison:${BISON_VERSION} AS bison-download
FROM ${SOURCES_REPO}/autoconf:${AUTOCONF_VERSION} AS autoconf-download
FROM ${SOURCES_REPO}/automake:${AUTOMAKE_VERSION} AS automake-download
FROM ${SOURCES_REPO}/musl-fts:${FTS_VERSION} AS musl-fts-download
FROM ${SOURCES_REPO}/libtool:${LIBTOOL_VERSION} AS libtool-download
FROM ${SOURCES_REPO}/libelf:${LIBELF_VERSION} AS libelf-download
FROM ${SOURCES_REPO}/xz:${XZUTILS_VERSION} AS xz-download
FROM ${SOURCES_REPO}/kmod:${KMOD_VERSION} AS kmod-download
FROM ${SOURCES_REPO}/dracut:${DRACUT_VERSION} AS dracut-download
FROM ${SOURCES_REPO}/libaio:${LIBAIO_VERSION} AS libaio-download
FROM ${SOURCES_REPO}/lvm2:${LVM2_VERSION} AS lvm2-download
FROM ${SOURCES_REPO}/multipath-tools:${MULTIPATH_TOOLS_VERSION} AS multipath-tools-download
FROM ${SOURCES_REPO}/json-c:${JSONC_VERSION} AS json-c-download
FROM ${SOURCES_REPO}/cmake:${CMAKE_VERSION} AS cmake-download
FROM ${SOURCES_REPO}/dwarves:${DWARVES_VERSION} AS dwarves-download
FROM ${SOURCES_REPO}/libbpf:${LIBBPF_VERSION} AS libbpf-download
FROM ${SOURCES_REPO}/argp-standalone:${ARGP_STANDALONE_VERSION} AS argp-standalone-download
FROM ${SOURCES_REPO}/musl-obstack:${MUSL_OBSTACK_VERSION} AS musl-obstack-download
FROM ${SOURCES_REPO}/elfutils:${ELFUTILS_VERSION} AS elfutils-download
FROM ${SOURCES_REPO}/urcu:${URCU_VERSION} AS urcu-download
FROM ${SOURCES_REPO}/parted:${PARTED_VERSION} AS parted-download
FROM ${SOURCES_REPO}/e2fsprogs:${E2FSPROGS_VERSION} AS e2fsprogs-download
FROM ${SOURCES_REPO}/dosfstools:${DOSFSTOOLS_VERSION} AS dosfstools-download
FROM ${SOURCES_REPO}/libtirpc:${LIBTIRPC_VERSION} AS libtirpc-download
FROM ${SOURCES_REPO}/libnl:${LIBNL_VERSION} AS libnl-download
FROM ${SOURCES_REPO}/libevent:${LIBEVENT_VERSION} AS libevent-download
FROM ${SOURCES_REPO}/keyutils:${KEYUTILS_VERSION} AS keyutils-download
FROM ${SOURCES_REPO}/nfs-utils:${NFS_UTILS_VERSION} AS nfs-utils-download
FROM ${SOURCES_REPO}/cryptsetup:${CRYPTSETUP_VERSION} AS cryptsetup-download
FROM ${SOURCES_REPO}/grub:${GRUB_VERSION} AS grub-download
FROM ${SOURCES_REPO}/freetype:${FREETYPE_VERSION} AS freetype-download
FROM ${SOURCES_REPO}/unifont:${UNIFONT_VERSION} AS unifont-download
FROM ${SOURCES_REPO}/pam:${PAM_VERSION} AS pam-download
FROM ${SOURCES_REPO}/cracklib:${CRACKLIB_VERSION} AS cracklib-download
FROM ${SOURCES_REPO}/libpwquality:${LIBPWQUALITY_VERSION} AS libpwquality-download
FROM ${SOURCES_REPO}/shadow:${SHADOW_VERSION} AS shadow-download
FROM ${SOURCES_REPO}/aports:${APORTS_VERSION} AS aports-download
FROM ${SOURCES_REPO}/busybox:${BUSYBOX_VERSION} AS busybox-download
FROM ${SOURCES_REPO}/musl:${MUSL_VERSION} AS musl-download
FROM ${SOURCES_REPO}/gcc:${GCC_VERSION} AS gcc-download
FROM ${SOURCES_REPO}/gmp:${GMP_VERSION} AS gmp-download
FROM ${SOURCES_REPO}/mpc:${MPC_VERSION} AS mpc-download
FROM ${SOURCES_REPO}/mpfr:${MPFR_VERSION} AS mpfr-download
FROM ${SOURCES_REPO}/make:${MAKE_VERSION} AS make-download
FROM ${SOURCES_REPO}/binutils:${BINUTILS_VERSION} AS binutils-download
FROM ${SOURCES_REPO}/popt:${POPT_VERSION} AS popt-download
FROM ${SOURCES_REPO}/m4:${M4_VERSION} AS m4-download
FROM ${SOURCES_REPO}/readline:${READLINE_VERSION} AS readline-download
FROM ${SOURCES_REPO}/perl:${PERL_VERSION} AS perl-download
FROM ${SOURCES_REPO}/coreutils:${COREUTILS_VERSION} AS coreutils-download
FROM ${SOURCES_REPO}/findutils:${FINDUTILS_VERSION} AS findutils-download
FROM ${SOURCES_REPO}/grep:${GREP_VERSION} AS grep-download
FROM ${SOURCES_REPO}/gperf:${GPERF_VERSION} AS gperf-download
FROM ${SOURCES_REPO}/diffutils:${DIFFUTILS_VERSION} AS diffutils-download
FROM ${SOURCES_REPO}/sudo:${SUDO_VERSION} AS sudo-download
FROM ${SOURCES_REPO}/pax-utils:${PAX_UTILS_VERSION} AS pax-utils-download
FROM ${SOURCES_REPO}/openscsi:${OPEN_SCSI_VERSION} AS openscsi-download
FROM ${SOURCES_REPO}/gdb:${GDB_VERSION} AS gdb-download
FROM ${SOURCES_REPO}/libffi:${LIBFFI_VERSION} AS libffi-download
FROM ${SOURCES_REPO}/tpm2-tss:${TPM2_TSS_VERSION} AS tpm2-tss-download
FROM ${SOURCES_REPO}/libucontext:${LIBUCONTEXT_VERSION} AS libucontext-download
FROM ${SOURCES_REPO}/libxml2:${LIBXML2_VERSION} AS libxml2-download
FROM ${SOURCES_REPO}/gzip:${GZIP_VERSION} AS gzip-download
FROM ${SOURCES_REPO}/bash:${BASH_VERSION} AS bash-tarball-download
FROM sources-downloader-base AS bash-download
# Patch level is the number of patches upstream bash has released for this version https://ftp.gnu.org/gnu/bash/bash-${BASH_VERSION}-patches/
# It is bumped separately from BASH_VERSION by updatecli.d/core-system.yaml
ARG PATCH_LEVEL=20
COPY --from=bash-tarball-download /sources/downloads/bash.tar.gz /sources/downloads/
# The version is read from the top directory of the tarball instead of a stage
# ARG, so BASH_VERSION keeps a single default for updatecli and for hand bumps.
RUN tar -xf bash.tar.gz && rm bash.tar.gz && src=$(echo bash-*) && echo "${src#bash-}" > /sources/bash-version && mv "${src}" bash
# Get the patches from https://ftp.gnu.org/gnu/bash/bash-${BASH_VERSION}-patches/
# They are in the format bash$BASH_VERSION_NO_DOT-NNN where NNN is a 3-digit zero-padded index
# starting at 001.
# Each patch has to match its sha256 in files/bash/patches.sha256 before it is applied.
# hack/refresh-source-checksums.sh rewrites that file when BASH_VERSION or PATCH_LEVEL moves.
COPY files/bash/patches.sha256 /sources/bash-patches.sha256
WORKDIR /sources/downloads/bash
RUN bash_version=$(cat /sources/bash-version); \
    for i in $(seq 1 ${PATCH_LEVEL}); do \
        patch_num=$(printf '%03d' ${i}); \
        patch_name=bash${bash_version//./}-${patch_num}; \
        expected=$(awk -v f="${patch_name}" '$2 == f { print $1 }' /sources/bash-patches.sha256); \
        test -n "${expected}" || { echo "No sha256 pinned for ${patch_name} in files/bash/patches.sha256, run hack/refresh-source-checksums.sh bash"; exit 1; }; \
        echo "Applying bash patch ${patch_name}"; \
        matched=0; \
        for mirror in ${GNU_MIRROR_1} ${GNU_MIRROR_2} ${GNU_MIRROR_3}; do \
            rm -f bash-patch-${patch_num}.patch; \
            wget -q -T 30 -t 1 "${mirror}/bash/bash-${bash_version}-patches/${patch_name}" -O bash-patch-${patch_num}.patch || continue; \
            printf '%s  %s\n' "${expected}" bash-patch-${patch_num}.patch > /tmp/bash-patch.sha256; \
            if sha256sum -c /tmp/bash-patch.sha256; then matched=1; break; fi; \
        done; \
        test "${matched}" -eq 1 || { echo "No mirror served bash patch ${patch_name} with the pinned sha256"; exit 1; }; \
        patch -p0 < bash-patch-${patch_num}.patch; \
    done
WORKDIR /sources/downloads

FROM ${SOURCES_REPO}/libkcapi:${LIBKCAPI_VERSION} AS libkcapi-download
FROM ${SOURCES_REPO}/shim:${SHIM_VERSION} AS shim-download
FROM ${SOURCES_REPO}/libiconv:${ICONV_VERSION} AS libiconv-download
FROM ${SOURCES_REPO}/bc:${BC_VERSION} AS bc-download
FROM ${SOURCES_REPO}/patch:${PATCH_VERSION} AS patch-download
FROM ${SOURCES_REPO}/pcre2:${PCRE2_VERSION} AS pcre2-download
FROM ${SOURCES_REPO}/glib:${GLIB_VERSION} AS glib-download
FROM ${SOURCES_REPO}/qemu:${QEMU_AGENT_VERSION} AS qemu-download
FROM ${SOURCES_REPO}/mspack:${MSPACK_VERSION} AS mspack-download
FROM ${SOURCES_REPO}/open-vm-tools:${OPENVM_TOOLS_VERSION} AS open-vm-tools-download
FROM ${SOURCES_REPO}/tzcode:${TZCODE_VERSION} AS tzcode-download
FROM ${SOURCES_REPO}/tzdata:${TZDATA_VERSION} AS tzdata-download
FROM ${SOURCES_REPO}/wireless-regdb:${WIRELESS_REGDB_VERSION} AS wireless-regdb-download
FROM scratch AS sources-downloader
COPY --from=curl-download /sources/downloads/curl.tar.gz /sources/downloads/
COPY --from=rsync-download /sources/downloads/rsync.tar.gz /sources/downloads/
COPY --from=xxhash-download /sources/downloads/xxhash.tar.gz /sources/downloads/
COPY --from=zstd-download /sources/downloads/zstd.tar.gz /sources/downloads/
COPY --from=lz4-download /sources/downloads/lz4.tar.gz /sources/downloads/
COPY --from=zlib-download /sources/downloads/zlib.tar.gz /sources/downloads/
COPY --from=acl-download /sources/downloads/acl.tar.gz /sources/downloads/
COPY --from=attr-download /sources/downloads/attr.tar.gz /sources/downloads/
COPY --from=audit-download /sources/downloads/audit.tar.gz /sources/downloads/
COPY --from=gawk-download /sources/downloads/gawk.tar.xz /sources/downloads/
COPY --from=ca-certificates-download /sources/downloads/ca-certificates.tar.bz2 /sources/downloads/
COPY --from=systemd-download /sources/downloads/systemd.tar.gz /sources/downloads/
COPY --from=libcap-download /sources/downloads/libcap.tar.xz /sources/downloads/
COPY --from=util-linux-download /sources/downloads/util-linux.tar.xz /sources/downloads/
COPY --from=python-download /sources/downloads/Python.tar.xz /sources/downloads/
COPY --from=sqlite3-download /sources/downloads/sqlite3.tar.gz /sources/downloads/
COPY --from=openssl-download /sources/downloads/openssl.tar.gz /sources/downloads/
COPY --from=openssl-fips-download /sources/downloads/openssl-fips.tar.gz /sources/downloads/
COPY --from=openssh-download /sources/downloads/openssh.tar.gz /sources/downloads/
COPY --from=pkgconf-download /sources/downloads/pkgconf.tar.xz /sources/downloads/
COPY --from=dbus-download /sources/downloads/dbus.tar.xz /sources/downloads/
COPY --from=expat-download /sources/downloads/expat.tar.gz /sources/downloads/
COPY --from=libseccomp-download /sources/downloads/libseccomp.tar.gz /sources/downloads/
COPY --from=strace-download /sources/downloads/strace.tar.xz /sources/downloads/
COPY --from=less-download /sources/downloads/less.tar.gz /sources/downloads/
COPY --from=ncurses-download /sources/downloads/ncurses.tar.gz /sources/downloads/
COPY --from=kbd-download /sources/downloads/kbd.tar.gz /sources/downloads/
COPY --from=iptables-download /sources/downloads/iptables.tar.xz /sources/downloads/
COPY --from=libmnl-download /sources/downloads/libmnl.tar.bz2 /sources/downloads/
COPY --from=libnftnl-download /sources/downloads/libnftnl.tar.xz /sources/downloads/
COPY --from=nftables-download /sources/downloads/nftables.tar.xz /sources/downloads/
COPY --from=wireguard-tools-download /sources/downloads/wireguard-tools.tar.xz /sources/downloads/
COPY --from=talloc-download /sources/downloads/talloc.tar.gz /sources/downloads/
COPY --from=cifs-utils-download /sources/downloads/cifs-utils.tar.bz2 /sources/downloads/
COPY --from=iproute2-download /sources/downloads/iproute2.tar.xz /sources/downloads/
COPY --from=linux-download /sources/downloads/linux.tar.xz /sources/downloads/
COPY --from=flex-download /sources/downloads/flex.tar.gz /sources/downloads/
COPY --from=bison-download /sources/downloads/bison.tar.xz /sources/downloads/
COPY --from=autoconf-download /sources/downloads/autoconf.tar.xz /sources/downloads/
COPY --from=automake-download /sources/downloads/automake.tar.xz /sources/downloads/
COPY --from=musl-fts-download /sources/downloads/musl-fts.tar.gz /sources/downloads/
COPY --from=libtool-download /sources/downloads/libtool.tar.xz /sources/downloads/
COPY --from=libelf-download /sources/downloads/libelf.tar.gz /sources/downloads/
COPY --from=xz-download /sources/downloads/xz.tar.gz /sources/downloads/
COPY --from=kmod-download /sources/downloads/kmod.tar.gz /sources/downloads/
COPY --from=dracut-download /sources/downloads/dracut.tar.gz /sources/downloads/
COPY --from=libaio-download /sources/downloads/libaio.tar.gz /sources/downloads/
COPY --from=lvm2-download /sources/downloads/lvm2.tgz /sources/downloads/
COPY --from=multipath-tools-download /sources/downloads/multipath-tools.tar.gz /sources/downloads/
COPY --from=json-c-download /sources/downloads/json-c.tar.gz /sources/downloads/
COPY --from=cmake-download /sources/downloads/cmake.tar.gz /sources/downloads/
COPY --from=urcu-download /sources/downloads/urcu.tar.bz2 /sources/downloads/
COPY --from=parted-download /sources/downloads/parted.tar.xz /sources/downloads/
COPY --from=e2fsprogs-download /sources/downloads/e2fsprogs.tar.xz /sources/downloads/
COPY --from=dosfstools-download /sources/downloads/dosfstools.tar.gz /sources/downloads/
COPY --from=libtirpc-download /sources/downloads/libtirpc.tar.bz2 /sources/downloads/
COPY --from=libnl-download /sources/downloads/libnl.tar.gz /sources/downloads/
COPY --from=libevent-download /sources/downloads/libevent.tar.gz /sources/downloads/
COPY --from=keyutils-download /sources/downloads/keyutils.tar.gz /sources/downloads/
COPY --from=nfs-utils-download /sources/downloads/nfs-utils.tar.xz /sources/downloads/
COPY --from=cryptsetup-download /sources/downloads/cryptsetup.tar.xz /sources/downloads/
COPY --from=grub-download /sources/downloads/grub.tar.xz /sources/downloads/
COPY --from=freetype-download /sources/downloads/freetype.tar.xz /sources/downloads/
COPY --from=unifont-download /sources/downloads/unifont.bdf.gz /sources/downloads/
COPY --from=pam-download /sources/downloads/pam.tar.xz /sources/downloads/
COPY --from=cracklib-download /sources/downloads/cracklib.tar.bz2 /sources/downloads/
COPY --from=libpwquality-download /sources/downloads/libpwquality.tar.bz2 /sources/downloads/
COPY --from=shadow-download /sources/downloads/shadow.tar.xz /sources/downloads/
COPY --from=aports-download /sources/downloads/aports.tar.gz /sources/downloads/
COPY --from=busybox-download /sources/downloads/busybox.tar.bz2 /sources/downloads/
COPY --from=musl-download /sources/downloads/musl.tar.gz /sources/downloads/
COPY --from=gcc-download /sources/downloads/gcc.tar.xz /sources/downloads/
COPY --from=gmp-download /sources/downloads/gmp.tar.bz2 /sources/downloads/
COPY --from=mpc-download /sources/downloads/mpc.tar.xz /sources/downloads/
COPY --from=mpfr-download /sources/downloads/mpfr.tar.bz2 /sources/downloads/
COPY --from=make-download /sources/downloads/make.tar.gz /sources/downloads/
COPY --from=binutils-download /sources/downloads/binutils.tar.xz /sources/downloads/
COPY --from=popt-download /sources/downloads/popt.tar.gz /sources/downloads/
COPY --from=m4-download /sources/downloads/m4.tar.xz /sources/downloads/
COPY --from=readline-download /sources/downloads/readline.tar.gz /sources/downloads/
COPY --from=perl-download /sources/downloads/perl.tar.gz /sources/downloads/
COPY --from=coreutils-download /sources/downloads/coreutils.tar.xz /sources/downloads/
COPY --from=findutils-download /sources/downloads/findutils.tar.xz /sources/downloads/
COPY --from=grep-download /sources/downloads/grep.tar.xz /sources/downloads/
COPY --from=gperf-download /sources/downloads/gperf.tar.gz /sources/downloads/
COPY --from=diffutils-download /sources/downloads/diffutils.tar.xz /sources/downloads/
COPY --from=sudo-download /sources/downloads/sudo.tar.gz /sources/downloads/
COPY --from=pax-utils-download /sources/downloads/pax-utils.tar.gz /sources/downloads/
COPY --from=openscsi-download /sources/downloads/openscsi.tar.gz /sources/downloads/
COPY --from=gdb-download /sources/downloads/gdb.tar.gz /sources/downloads/
COPY --from=libffi-download /sources/downloads/libffi.tar.gz /sources/downloads/
COPY --from=tpm2-tss-download /sources/downloads/tpm2-tss.tar.gz /sources/downloads/
COPY --from=libucontext-download /sources/downloads/libucontext.tar.gz /sources/downloads/
COPY --from=libxml2-download /sources/downloads/libxml2.tar.xz /sources/downloads/
COPY --from=gzip-download /sources/downloads/gzip.tar.xz /sources/downloads/
COPY --from=bash-download /sources/downloads/bash /sources/downloads/bash
COPY --from=libkcapi-download /sources/downloads/libkcapi.tar.gz /sources/downloads/
COPY --from=shim-download /sources/downloads/shim.tar.bz2 /sources/downloads/
COPY --from=libiconv-download /sources/downloads/libiconv.tar.gz /sources/downloads/
COPY --from=bc-download /sources/downloads/bc.tar.xz /sources/downloads/
COPY --from=patch-download /sources/downloads/patch.tar.gz /sources/downloads/
COPY --from=pcre2-download /sources/downloads/pcre2.tar.gz /sources/downloads/
COPY --from=glib-download /sources/downloads/glib.tar.xz /sources/downloads/
COPY --from=qemu-download /sources/downloads/qemu.tar.xz /sources/downloads/
COPY --from=mspack-download /sources/downloads/mspack.tar.gz /sources/downloads/
COPY --from=open-vm-tools-download /sources/downloads/open-vm-tools.tar.gz /sources/downloads
COPY --from=libnfnetlink-download /sources/downloads/libnfnetlink.tar.bz2 /sources/downloads/
COPY --from=libnetfilter_conntrack-download /sources/downloads/libnetfilter_conntrack.tar.xz /sources/downloads/
COPY --from=libnetfilter_cttimeout-download /sources/downloads/libnetfilter_cttimeout.tar.bz2 /sources/downloads/
COPY --from=libnetfilter_cthelper-download /sources/downloads/libnetfilter_cthelper.tar.bz2 /sources/downloads/
COPY --from=libnetfilter_queue-download /sources/downloads/libnetfilter_queue.tar.bz2 /sources/downloads/
COPY --from=conntrack-tools-download /sources/downloads/conntrack-tools.tar.xz /sources/downloads/
COPY --from=procps-ng-download /sources/downloads/procps-ng.tar.xz /sources/downloads/
COPY --from=dwarves-download /sources/downloads/dwarves.tar.gz /sources/downloads/
COPY --from=libbpf-download /sources/downloads/libbpf.tar.gz /sources/downloads/
COPY --from=argp-standalone-download /sources/downloads/argp-standalone.tar.gz /sources/downloads/
COPY --from=musl-obstack-download /sources/downloads/musl-obstack.tar.gz /sources/downloads/
COPY --from=elfutils-download /sources/downloads/elfutils.tar.bz2 /sources/downloads/
COPY --from=tzcode-download /sources/downloads/tzcode.tar.gz /sources/downloads/
COPY --from=tzdata-download /sources/downloads/tzdata.tar.gz /sources/downloads/
COPY --from=wireless-regdb-download /sources/downloads/wireless-regdb.tar.xz /sources/downloads/

########################################################
#
# Stage 0 - building the packages using the cross-compiler
#
########################################################

# Creates the system skeleton
# dirs, minimum files, symlinks, etc.
FROM stage0files AS skeleton
# No ARG VERSION here. Nothing in this stage uses it, but a declared ARG enters
# the environment of every RUN below it, so a different VERSION (the image jobs
# pass VERSION=main, the stage jobs pass none) gave skeleton, and every stage
# built on it, a different cache key. That included the kernel. VERSION is set
# at the end, in `toolchain` and `container`.
SHELL ["/bin/bash", "-c"]
RUN mkdir -p /sysroot
WORKDIR /sysroot
RUN mkdir -pv {boot,home,mnt,opt,srv,tmp} \
        {etc,var} \
        etc/{opt,sysconfig} \
        usr/{bin,sbin,lib} \
        usr/lib/firmware \
        usr/{,local/}{include,src} \
        usr/local/{bin,lib} \
        usr/{,local/}share/{color,dict,doc,info,locale,man} \
        usr/{,local/}share/{misc,terminfo,zoneinfo} \
        usr/{,local/}share/man/man{1..8} \
        var/{cache,local,log,mail,opt,spool} \
        var/lib/{color,misc,locate} \
        {dev,proc,sys,run}

RUN install -dv -m 0750 root
RUN install -dv -m 1777 var/tmp
RUN touch etc/hostname

RUN ln -sfv usr/sbin sbin # sbin -> usr/sbin
RUN ln -sfv usr/bin bin   # bin -> usr/bin
RUN ln -sfv usr/lib lib   # lib -> usr/lib
RUN ln -sfv usr/lib lib64 # lib64 -> usr/lib
RUN ln -sfv ../run var/run # var/run -> ../run important to be relative
RUN ln -sfv ../run/lock var/lock # var/lock -> run/lock
RUN ln -svf proc/mounts etc/mtab

RUN touch etc/shadow
RUN touch var/log/{btmp,lastlog,faillog,wtmp}
RUN chgrp -v utmp var/log/lastlog
RUN chmod -v 664 var/log/lastlog
RUN chmod -v 600 var/log/btmp

# TODO: Drop systemd users? not needed in container/toolchain images and final images already run sysusers to create basic users
COPY <<'EOF' etc/passwd
root:x:0:0:root:/root:/bin/bash
bin:x:1:1:bin:/dev/null:/usr/bin/false
daemon:x:6:6:Daemon User:/dev/null:/usr/bin/false
messagebus:x:18:18:D-Bus Message Daemon User:/run/dbus:/usr/bin/false
uuidd:x:80:80:UUID Generation Daemon User:/dev/null:/usr/bin/false
dbus:x:81:81:System Message Bus:/:/usr/sbin/nologin
systemd-coredump:x:980:980:systemd Core Dumper:/:/usr/sbin/nologin
systemd-network:x:979:979:systemd Network Management:/:/usr/sbin/nologin
systemd-oom:x:978:978:systemd Userspace OOM Killer:/:/usr/sbin/nologin
systemd-journal-remote:x:977:977:systemd Journal Remote:/:/usr/sbin/nologin
systemd-resolve:x:976:976:systemd Resolver:/:/usr/sbin/nologin
systemd-timesync:x:975:975:systemd Time Synchronization:/:/usr/sbin/nologin
nobody:x:65534:65534:Unprivileged User:/dev/null:/usr/bin/false
EOF

COPY <<'EOF' etc/group
root:x:0:
bin:x:1:daemon
sys:x:2:
kmem:x:3:
tape:x:4:
tty:x:5:
daemon:x:6:
floppy:x:7:
disk:x:8:
lp:x:9:
dialout:x:10:
audio:x:11:
video:x:12:
utmp:x:13:
cdrom:x:15:
adm:x:16:
messagebus:x:18:
input:x:24:
mail:x:34:
kvm:x:61:
uuidd:x:80:
wheel:x:97:
users:x:999:
nogroup:x:65534:
EOF


COPY <<'EOF' etc/profile
export PATH=/bin:/sbin:/usr/bin:/usr/sbin:/usr/local/bin/:/usr/local/sbin/

if [ `id -u` -eq 0 ] ; then
        unset HISTFILE
fi

# Set up some environment variables.
export USER=`id -un`
export LOGNAME=$USER
export HOSTNAME=`/bin/hostname`
export HISTSIZE=1000
export HISTFILESIZE=1000
export PAGER='/bin/more '
export EDITOR='/bin/vi'
# load other profiles under /etc/profile.d
if [ -d /etc/profile.d ]; then
  for i in /etc/profile.d/*.sh; do
    if [ -r $i ]; then
      . $i
    fi
  done
  unset i
fi
EOF

COPY <<'EOF' etc/issue
Hadron Linux (\d)
Kernel \r on an \m
EOF

COPY <<'EOF' etc/os-release
NAME="Hadron Linux"
PRETTY_NAME="Hadron Linux"
ID=hadron
BUILD_ID=rolling
EOF

COPY <<'EOF' etc/hosts
127.0.0.1   localhost localhost.localdomain
::1         localhost localhost.localdomain
EOF

###
### Busybox
###
FROM stage0build AS busybox-stage0
ARG JOBS
ARG MAX_LOAD
COPY --from=sources-downloader /sources/downloads/busybox.tar.bz2 /sources/

RUN cd /sources && tar -xf busybox.tar.bz2 && \
    mv busybox-* busybox && cd busybox && \
    make -s distclean && \
    make -s ARCH="${ARCH}" defconfig && \
    sed -i 's/\(CONFIG_\)\(.*\)\(INETD\)\(.*\)=y/# \1\2\3\4 is not set/g' .config && \
    sed -i 's/\(CONFIG_IFPLUGD\)=y/# \1 is not set/' .config && \
    sed -i 's/\(CONFIG_FEATURE_WTMP\)=y/# \1 is not set/' .config && \
    sed -i 's/\(CONFIG_FEATURE_UTMP\)=y/# \1 is not set/' .config && \
    sed -i 's/\(CONFIG_UDPSVD\)=y/# \1 is not set/' .config && \
    sed -i 's/\(CONFIG_TCPSVD\)=y/# \1 is not set/' .config && \
    sed -i 's/\(CONFIG_TC\)=y/# \1 is not set/' .config && \
    if [ "${ARCH}" != "x86-64" ]; then sed -i 's/\(CONFIG_SHA1_HWACCEL\)=y/# \1 is not set/' .config; fi && \
    make -s ARCH="${ARCH}" CROSS_COMPILE="${TARGET}-" -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && \
    make -s ARCH="${ARCH}" CROSS_COMPILE="${TARGET}-" -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} CONFIG_PREFIX="/sysroot" install

###
### MUSL
###
FROM stage0build AS musl-stage0
ARG JOBS
ARG MAX_LOAD
COPY --from=sources-downloader /sources/downloads/musl.tar.gz /sources/
RUN cd /sources && tar -xf musl.tar.gz && mv musl-* musl &&\
    cd musl && \
    ./configure --disable-warnings \
      CROSS_COMPILE=${TARGET}- \
      --prefix=/usr \
      --disable-static \
      --target=${TARGET} && \
      make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && \
      DESTDIR=/sysroot make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install

###
### GCC
###
FROM stage0build AS gcc-stage0
ARG JOBS
ARG MAX_LOAD
COPY --from=sources-downloader /sources/downloads/gcc.tar.xz .
COPY --from=sources-downloader /sources/downloads/gmp.tar.bz2 .
COPY --from=sources-downloader /sources/downloads/mpc.tar.xz .
COPY --from=sources-downloader /sources/downloads/mpfr.tar.bz2 .
RUN tar -xf gcc.tar.xz && mv gcc-* gcc
RUN tar -xf gmp.tar.bz2 && mv -v gmp-* gcc/gmp
RUN tar -xf mpc.tar.xz && mv -v mpc-* gcc/mpc
RUN tar -xf mpfr.tar.bz2 && mv -v mpfr-* gcc/mpfr
COPY patches/0001-gcc-atomic-template-body-gcc15.patch /gcc/
RUN cd /gcc && patch -p1 < 0001-gcc-atomic-template-body-gcc15.patch
RUN mkdir -p /sysroot/usr/include
WORKDIR /gcc/build
RUN ../configure --quiet \
        --prefix=/usr \
        --build=${HADRON_BUILD:-${BUILD_ARCH}} \
        --host=${TARGET} \
        --target=${TARGET} \
        --with-sysroot=/ \
        --disable-nls \
        --enable-languages=c,c++ \
        --enable-c99 \
        --enable-long-long \
        --disable-libmudflap \
        --disable-multilib \
        --disable-libsanitizer
RUN make -s ARCH="${ARCH}" CROSS_COMPILE="${TARGET}-" -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}}
RUN make -s ARCH="${ARCH}" CROSS_COMPILE="${TARGET}-" -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/sysroot install

###
### Make
###
FROM stage0build AS make-stage0
ARG JOBS
ARG MAX_LOAD
COPY --from=sources-downloader /sources/downloads/make.tar.gz /sources/

RUN cd /sources && tar -xf make.tar.gz && mv make-* make
WORKDIR /sources/make
COPY patches/0001-make-getopt-gcc15.patch .
RUN patch -p1 < 0001-make-getopt-gcc15.patch
RUN ./configure --quiet --prefix=/usr --build=${BUILD} --host=${TARGET} --disable-nls
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}}
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/sysroot install

###
### Binutils
###
FROM stage0build AS binutils-stage0
ARG JOBS
ARG MAX_LOAD
COPY --from=sources-downloader /sources/downloads/binutils.tar.xz .
RUN tar -xf binutils.tar.xz && mv binutils-* binutils

RUN <<EOT bash
    cd binutils &&
    ./configure --quiet \
       --prefix=/usr \
       --build=${HADRON_BUILD:-${BUILD_ARCH}} \
       --host=${TARGET} \
       --target=${TARGET} \
       --with-sysroot=/ \
       --disable-nls \
       --disable-multilib \
       --enable-shared && \
       make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && \
       make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/sysroot install ;
EOT

FROM make-stage0 AS kernel-headers-stage0
ARG JOBS
ARG MAX_LOAD

COPY --from=sources-downloader /sources/downloads/linux.tar.xz /sources/

WORKDIR /sources
RUN tar -xf linux.tar.xz && mv linux-* kernel
WORKDIR /sources/kernel
# This installs the headers
RUN if [ ${ARCH} = "aarch64" ]; then \
    export ARCH=arm64; \
    elif [ ${ARCH} = "riscv64" ]; then \
    export ARCH=riscv; \
    else \
    export ARCH=x86_64;\
    fi; make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} headers_install INSTALL_HDR_PATH=/linux-headers

########################################################
#
# Stage 1 - Assembling image from stage0 with build tools
#
########################################################

# Here we assemble our building image that we will use to build all the other packages, and assemble again from scratch+skeleton
FROM stage0files AS stage1-merge

COPY --from=skeleton /sysroot /skeleton

## GCC
COPY --from=gcc-stage0 /sysroot /gcc
RUN rsync -aHAX --keep-dirlinks /gcc/. /skeleton

## MUSL
COPY --from=musl-stage0 /sysroot /musl
RUN rsync -aHAX --keep-dirlinks /musl/. /skeleton/

## BUSYBOX
COPY --from=busybox-stage0 /sysroot /busybox
RUN rsync -aHAX --keep-dirlinks /busybox/. /skeleton/

## Make
COPY --from=make-stage0 /sysroot /make
RUN rsync -aHAX --keep-dirlinks /make/. /skeleton/

## Binutils
COPY --from=binutils-stage0 /sysroot /binutils
RUN rsync -aHAX --keep-dirlinks /binutils/. /skeleton/

# Provide ldconfig in the image
COPY --from=sources-downloader /sources/downloads/aports.tar.gz /aports/aports.tar.gz
WORKDIR /aports
RUN tar xf aports.tar.gz && mv aports-* aports
RUN cp aports/main/musl/ldconfig /skeleton/usr/bin/ldconfig && chmod +x /skeleton/usr/bin/ldconfig
## END of HACK

FROM scratch AS stage1-native

ARG VENDOR="hadron"
ENV VENDOR=${VENDOR}
ARG ARCH="x86-64"
ENV ARCH=${ARCH}
ARG BUILD_ARCH="x86_64"
ARG BUILD_ARCH
ENV BUILD_ARCH=${BUILD_ARCH}
ARG TARGET
ENV TARGET=${BUILD_ARCH}-${VENDOR}-linux-musl
ARG BUILD
ENV BUILD=${BUILD_ARCH}-pc-linux-musl
# Point to GCC wrappers so it understand the lto=auto flags
ENV AR="gcc-ar"
ENV NM="gcc-nm"
ENV RANLIB="gcc-ranlib"
ENV COMMON_CONFIGURE_ARGS="--quiet --prefix=/usr --host=${TARGET} --build=${TARGET} --enable-lto --enable-shared --disable-static"
ENV COMMON_MESON_FLAGS="--prefix=/usr --libdir=lib --buildtype=minsize -Dstrip=true"
# Standard aggressive size optimization flags
# -frandom-seed: with -flto, gcc names the sections of every object file after a random
# number (.gnu.lto_.profile.<number>), and the objects inside every static library built
# that way. Left alone it is different on every build, so libcrypto.a, libbpf.a, liby.a
# and libpython.a came out different every time.
ENV CFLAGS="-Os -pipe -fomit-frame-pointer -fno-unroll-loops -fno-asynchronous-unwind-tables -ffunction-sections -fdata-sections -flto=auto -frandom-seed=hadron"
ENV LDFLAGS="-Wl,--gc-sections -Wl,--as-needed -flto=auto -frandom-seed=hadron"
# TODO: we should set -march=x86-64-v2 to avoid compiling for old CPUs. Save space and its faster.
# A fixed build date for everything built on top of this stage. Without it, the
# same source built twice gives different bytes: gcc puts the build time in
# __DATE__/__TIME__ (Python, OpenSSL), `ar` stamps its members (liby.a, libelf.a,
# libbpf.a, libcrypto.a) and Python writes the source mtime into every .pyc.
# Stages that copy those outputs, the kernel build among them, key their COPY on
# the content of what they copy, so output that changes on every build changes
# the key on every build and the cache never hits. The value is arbitrary; it only
# has to be constant. The SOURCE_DATE_EPOCH build arg the CI passes does not reach
# the RUN steps, only the timestamps of the image layers.
ENV SOURCE_DATE_EPOCH=1735689600

COPY --from=stage1-merge /skeleton /
RUN --mount=type=bind,from=kernel-headers-stage0,source=/linux-headers,target=/khdr \
    cp -a /khdr/. /usr/


########################################################
# x86 hosted cross compiler for the emulated stages (HADRON_CROSS=cross).
# The build host has to be x86_64. Only tried with a riscv64 target.
########################################################
FROM alpine-build AS cross-gcc
RUN apk add --no-cache linux-headers
ARG BUILD_ARCH="x86_64"
ARG VENDOR="hadron"
ARG GCC_VERSION
ENV T=${BUILD_ARCH}-${VENDOR}-linux-musl
COPY --from=stage1-native /usr/include /rvroot/usr/include
COPY --from=stage1-native /usr/lib /rvroot/usr/lib
WORKDIR /s
COPY --from=sources-downloader /sources/downloads/binutils.tar.xz /sources/downloads/gcc.tar.xz /sources/downloads/gmp.tar.bz2 /sources/downloads/mpc.tar.xz /sources/downloads/mpfr.tar.bz2 /s/
RUN for f in *.tar.*; do tar -xf $f; done && mv binutils-* binutils && mv gcc-* gcc && mv gmp-* gcc/gmp && mv mpc-* gcc/mpc && mv mpfr-* gcc/mpfr
COPY patches/0001-gcc-atomic-template-body-gcc15.patch /s/gcc/
RUN cd gcc && patch -p1 < 0001-gcc-atomic-template-body-gcc15.patch
RUN mkdir bb && cd bb && ../binutils/configure --quiet --prefix=/cross --without-zstd --target=$T --with-sysroot=/ --disable-nls --disable-multilib --enable-plugins --disable-werror && make -s -j$(nproc) MAKEINFO=true && make -s install MAKEINFO=true
RUN mkdir bg && cd bg && PATH=/cross/bin:$PATH ../gcc/configure --quiet --prefix=/cross --without-zstd --target=$T --with-sysroot=/ --with-build-sysroot=/rvroot --with-gxx-include-dir=//usr/include/c++/${GCC_VERSION} --disable-nls --enable-languages=c,c++ --enable-c99 --enable-long-long --disable-libmudflap --disable-multilib --disable-libsanitizer --disable-bootstrap LDFLAGS="-static-libstdc++ -static-libgcc" && PATH=/cross/bin:$PATH make -s -j$(nproc) all-gcc MAKEINFO=true && PATH=/cross/bin:$PATH make -s install-gcc MAKEINFO=true
RUN mkdir -p /cross/shim /cross/lib/bfd-plugins && ln -s $(find /cross/libexec -name liblto_plugin.so) /cross/lib/bfd-plugins/ && for t in gcc g++ c++ cpp gcc-ar gcc-nm gcc-ranlib ar as ld nm ranlib strip objcopy objdump readelf; do if [ -e /cross/bin/$T-$t ]; then ln -s /cross/bin/$T-$t /cross/shim/$t; ln -s /cross/bin/$T-$t /cross/shim/$T-$t; fi; done && ln -s /cross/bin/$T-gcc /cross/shim/cc && ln -s /cross/bin/$T-gcc /cross/shim/$T-cc
RUN mkdir -p /loader && cp -L /lib/ld-musl-x86_64.so.1 /loader/

# What a cross gcc does not build (libgcc, crt files, fixed headers) comes from the native gcc.
FROM stage1-native AS stage1-cross
ARG GCC_VERSION
COPY --from=cross-gcc /cross /cross
COPY --from=cross-gcc /loader/ld-musl-x86_64.so.1 /lib/ld-musl-x86_64.so.1
RUN n=/usr/lib/gcc/${TARGET}/${GCC_VERSION}; c=/cross/lib/gcc/${TARGET}/${GCC_VERSION}; mkdir -p $c && for f in $n/*; do [ -e $c/${f##*/} ] || ln -s $f $c/; done; rm -rf $c/include $c/include-fixed; ln -s $n/include $c/include; [ ! -d $n/include-fixed ] || ln -s $n/include-fixed $c/include-fixed
ENV PATH=/cross/shim:$PATH
RUN cd /tmp && gcc -dumpmachine && gcc --version | head -1 && printf '#include <stdio.h>\nint main(){puts("ok");}\n' > /tmp/a.c && gcc -Os -flto=auto /tmp/a.c -o /tmp/a && /tmp/a && printf '#include <iostream>\nint main(){std::cout<<"ok\\n";}\n' > /tmp/b.cc && g++ -Os -flto=auto /tmp/b.cc -o /tmp/b && /tmp/b && rm /tmp/a* /tmp/b*

FROM stage1-${HADRON_CROSS} AS stage1


# This environment now should be vanilla, ready to build the rest of the system
FROM stage1 AS test1

RUN ls -liah /
RUN gcc --version
RUN make -s --version

# This is a test to check if gcc is working
COPY ./tests/gcc/test.c test.c
RUN gcc -Wall test.c -o test
RUN ./test

########################################################
#
# Stage 1.5 - Building the packages for the final image
#
########################################################

## musl
FROM stage1 AS musl
ARG JOBS
ARG MAX_LOAD

WORKDIR /sources
COPY --from=sources-downloader /sources/downloads/musl.tar.gz /sources
RUN tar -xf musl.tar.gz && mv musl-* musl
WORKDIR /sources/musl
# CVE-2026-107891: integer overflows in regcomp, which can cause out-of-bounds
# heap writes. All musl versions up to 1.2.6 are affected. Remove this patch
# when MUSL_VERSION moves to 1.2.7, which contains the fix.
COPY patches/0001-musl-regcomp-int-overflow-cve-2026-107891.patch /sources/musl/
RUN patch -p1 < 0001-musl-regcomp-int-overflow-cve-2026-107891.patch
# Special flags for musl as its a libc and behaves differently
# drop lto and some optimizations that seems to break stuff
# drop -ffunction-sections/-fdata-sections: limited benefit for libc, risky with linker GC
# drop -march=native: preserves sysroot portability
# drop -fno-plt / -fno-semantic-interposition: avoids subtle ELF interposition issues
ENV CFLAGS="-Os -pipe -fno-unwind-tables -fno-asynchronous-unwind-tables -fno-stack-protector -fno-strict-aliasing"
ENV LDFLAGS="-Wl,--hash-style=both"
RUN ./configure --disable-warnings \
      --prefix=/usr \
      --disable-static && \
      make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && \
      DESTDIR=/sysroot make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install

# getent is not part of musl itself; Alpine ships it in musl-utils, built from
# a small standalone getent.c kept in aports (same source we already use for
# ldconfig). Third-party scripts (k3s installers etc.) expect it, so compile
# it here and install it into the sysroot alongside musl.
COPY --from=sources-downloader /sources/downloads/aports.tar.gz /sources/
WORKDIR /sources
RUN tar -xf aports.tar.gz && mv aports-* aports && \
    gcc ${CFLAGS} ${LDFLAGS} aports/main/musl/getent.c -o getent && \
    install -Dm755 getent /sysroot/usr/bin/getent

## pkgconfig
FROM stage1 AS pkgconfig
ARG JOBS
ARG MAX_LOAD
COPY --from=sources-downloader /sources/downloads/pkgconf.tar.xz /sources/

RUN mkdir -p /sources && cd /sources && tar -xf pkgconf.tar.xz && mv pkgconf-* pkgconfig && \
    cd pkgconfig && mkdir -p /pkgconfig && ./configure --quiet ${COMMON_CONFIGURE_ARGS} --disable-dependency-tracking --prefix=/usr --sysconfdir=/etc \
    --mandir=/usr/share/man \
    --infodir=/usr/share/info \
    --localstatedir=/var \
    --with-pkg-config-dir=/usr/local/lib/pkgconfig:/usr/local/share/pkgconfig:/usr/lib/pkgconfig:/usr/share/pkgconfig && \
    make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && \
    make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/pkgconfig install && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install && ln -s pkgconf /pkgconfig/usr/bin/pkg-config

## xxhash
FROM stage1 AS xxhash
ARG JOBS
ARG MAX_LOAD
COPY --from=sources-downloader /sources/downloads/xxhash.tar.gz /sources/
ENV CC="gcc"
RUN mkdir -p /sources && cd /sources && tar -xf xxhash.tar.gz && mv xxHash-* xxhash && \
    cd xxhash && mkdir -p /xxhash && CC=gcc make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} prefix=/usr DESTDIR=/xxhash && \
    make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} prefix=/usr DESTDIR=/xxhash install && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} prefix=/usr install

## zstd
FROM xxhash AS zstd
ARG JOBS
ARG MAX_LOAD
COPY --from=sources-downloader /sources/downloads/zstd.tar.gz /sources/
RUN mkdir -p /zstd
WORKDIR /sources
RUN tar -xf zstd.tar.gz && mv zstd-* zstd
WORKDIR /sources/zstd
ENV CC=gcc
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/zstd prefix=/usr
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/zstd prefix=/usr install
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} prefix=/usr install

## lz4
FROM zstd AS lz4
ARG JOBS
ARG MAX_LOAD
COPY --from=sources-downloader /sources/downloads/lz4.tar.gz /sources/

RUN mkdir -p /sources && cd /sources && tar -xf lz4.tar.gz && mv lz4-* lz4 && \
    cd lz4 && mkdir -p /lz4 && CC=gcc make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} prefix=/usr DESTDIR=/lz4 && \
    make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} prefix=/usr DESTDIR=/lz4 install && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} prefix=/usr install

## attr
FROM lz4 AS attr
ARG JOBS
ARG MAX_LOAD
COPY --from=sources-downloader /sources/downloads/attr.tar.gz /sources/

RUN mkdir -p /attr

WORKDIR /sources
RUN tar -xf attr.tar.gz && mv attr-* attr
WORKDIR /sources/attr
RUN ./configure ${COMMON_CONFIGURE_ARGS} --disable-dependency-tracking --sysconfdir=/etc \
    --mandir=/usr/share/man \
    --localstatedir=/var \
    --disable-nls
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/attr
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}}  DESTDIR=/attr install
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install

## acl
FROM attr AS acl
ARG JOBS
ARG MAX_LOAD
COPY --from=sources-downloader /sources/downloads/acl.tar.gz /sources/

RUN mkdir -p /sources && cd /sources && tar -xf acl.tar.gz && mv acl-* acl && \
    cd acl && mkdir -p /acl && ./configure ${COMMON_CONFIGURE_ARGS} --disable-dependency-tracking --disable-nls --libexecdir=/usr/libexec && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/acl && \
    make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/acl install && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install

## popt as static as only cryptsetup needs it
FROM acl AS popt
ARG JOBS
ARG MAX_LOAD
COPY --from=sources-downloader /sources/downloads/popt.tar.gz /sources/
RUN cd /sources && \
    tar -xf popt.tar.gz && mv popt-* popt && \
    cd popt && mkdir -p /popt && ./configure  --quiet --prefix=/usr --host=${TARGET} --build=${BUILD} --enable-lto --disable-dependency-tracking --disable-shared --enable-static && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/popt && \
    make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/popt install

## zlib
FROM acl AS zlib
ARG JOBS
ARG MAX_LOAD
COPY --from=sources-downloader /sources/downloads/zlib.tar.gz /sources/
RUN mkdir -p /zlib
WORKDIR /sources
RUN tar -xf zlib.tar.gz && mv zlib-* zlib
WORKDIR /sources/zlib
RUN ./configure --shared --prefix=/usr
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/zlib
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/zlib install
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install

## gawk
FROM zlib AS gawk
ARG JOBS
ARG MAX_LOAD
COPY --from=sources-downloader /sources/downloads/gawk.tar.xz /sources/

RUN mkdir -p /sources && cd /sources && tar -xf gawk.tar.xz && mv gawk-* gawk && \
    cd gawk && mkdir -p /gawk && ./configure ${COMMON_CONFIGURE_ARGS} --disable-dependency-tracking --prefix=/usr -sysconfdir=/etc \
    --mandir=/usr/share/man \
    --infodir=/usr/share/info \
    --disable-nls \
    --disable-pma && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/gawk && \
    make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/gawk install && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install

## rsync
FROM gawk AS rsync
ARG JOBS
ARG MAX_LOAD
COPY --from=sources-downloader /sources/downloads/rsync.tar.gz /sources/

RUN mkdir -p /sources && cd /sources && tar -xf rsync.tar.gz && mv rsync-* rsync && \
    cd rsync && mkdir -p /rsync && \
    ./configure ${COMMON_CONFIGURE_ARGS} \
    --sysconfdir=/etc \
    --mandir=/usr/share/man \
    --localstatedir=/var \
    --enable-acl-support \
    --enable-xattr-support \
    --disable-roll-simd \
    --enable-xxhash \
    --with-rrsync \
    --without-included-popt \
    --without-included-zlib \
    --disable-md2man \
    --disable-nls \
    --disable-idn \
    --disable-openssl && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/rsync && \
    make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/rsync install && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install

## binutils
FROM stage1 AS binutils
ARG JOBS
ARG MAX_LOAD
COPY --from=sources-downloader /sources/downloads/binutils.tar.xz /sources/
RUN cd /sources && \
    tar -xf binutils.tar.xz && mv binutils-* binutils && \
    cd binutils && mkdir -p /binutils
WORKDIR /sources/binutils
ENV AR=ar
ENV GCC=gcc
ENV AS=as
ENV STRIP=strip
ENV NM=nm
ENV RANLIB=ranlib
RUN ./configure ${COMMON_CONFIGURE_ARGS}
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/binutils
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/binutils install
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install
# TARGET-prefixed symlinks so CROSS_COMPILE=${TARGET}- works out of the box on
# native arm64/x86_64 builds (kbuild probes ${CROSS_COMPILE}ld etc.; without
# these, cross-compile workflows fail even though the native tools can handle
# the same arch).
RUN for d in /binutils/usr/bin /usr/bin; do \
      cd "$d" && for t in addr2line ar as c++filt elfedit gprof ld ld.bfd nm \
                          objcopy objdump ranlib readelf size strings strip; do \
        [ -e "$t" ] && [ ! -e "${TARGET}-$t" ] && ln -sf "$t" "${TARGET}-$t"; \
      done; \
    done

## m4 (from stage1, ready to be used in the final image)
FROM stage1 AS m4
ARG JOBS
ARG MAX_LOAD
COPY --from=sources-downloader /sources/downloads/m4.tar.xz /sources/
RUN cd /sources && \
    tar -xf m4.tar.xz && mv m4-* m4 && \
    cd m4 && mkdir -p /m4 && ./configure ${COMMON_CONFIGURE_ARGS} --disable-dependency-tracking && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/m4 && \
    make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/m4 install && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install

## readline
FROM stage1 AS readline
ARG JOBS
ARG MAX_LOAD
COPY --from=sources-downloader /sources/downloads/readline.tar.gz /sources/
RUN cd /sources && \
    tar -xf readline.tar.gz && mv readline-* readline && \
    cd readline && mkdir -p /readline && ./configure ${COMMON_CONFIGURE_ARGS} --disable-dependency-tracking && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/readline && \
    make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/readline install && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install
## flex
FROM stage1 AS flex
ARG JOBS
ARG MAX_LOAD
COPY --from=sources-downloader /sources/downloads/flex.tar.gz /sources/
COPY --from=m4 /m4 /
RUN mkdir -p /flex
RUN mkdir -p /sources && cd /sources && tar -xf flex.tar.gz && mv flex-* flex
WORKDIR /sources/flex
RUN ./configure --quiet --prefix=/usr --build=${BUILD} --enable-shared --disable-static --infodir=/usr/share/info --mandir=/usr/share/man
RUN make -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}}
RUN make -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/flex install

## perl
## Configure writes the time it ran into config.h, Config_heavy.pl and perlbug, taking it
## from `date` with no way to override it, so the sed below pins it. Without it perl came
## out different on every build. It also records who ran it and where: the user, the
## host and domain name (the domain comes from the resolv.conf of the machine running
## the build), and `uname -a` / `uname -r` of the build machine's kernel. Those differ
## between CI runners, so they are pinned with -D as well.
FROM m4 AS perl
ARG JOBS
ARG MAX_LOAD
ENV CFLAGS="${CFLAGS} -static -ffunction-sections -fdata-sections -Bsymbolic-functions"
ENV LDFLAGS="-Wl,--gc-sections"
ENV PERL_CROSS=1.6.2
COPY --from=sources-downloader /sources/downloads/perl.tar.gz /sources/
RUN cd /sources && \
    tar -xf perl.tar.gz && mv perl5-* perl && \
    cd perl && \
       sed -i 's|^cf_time=.*\$date.*|cf_time="Wed Jan  1 00:00:00 UTC 2025"|' Configure && \
       grep -q '^cf_time="Wed Jan  1 00:00:00 UTC 2025"$' Configure && sh -n Configure && \
       ln -s /usr/bin/gcc /usr/bin/cc && ./Configure -s -des -Dprefix=/usr -Dcccdlflags='-fPIC' \
       -Dccdlflags='-rdynamic' \
       -Dprivlib=/usr/share/perl5/core_perl \
       -Darchlib=/usr/lib/perl5/core_perl \
       -Dvendorprefix=/usr \
       -Dvendorlib=/usr/share/perl5/vendor_perl \
       -Dvendorarch=/usr/lib/perl5/vendor_perl \
       -Dsiteprefix=/usr/local \
       -Dsitelib=/usr/local/share/perl5/site_perl \
       -Dsitearch=/usr/local/lib/perl5/site_perl \
       -Dlocincpth=' ' \
       -Doptimize="-flto=auto -O2" \
       -Duselargefiles \
       -Dusethreads \
       -Duseshrplib \
       -Dd_semctl_semun \
       -Dman1dir=/usr/share/man/man1 \
       -Dman3dir=/usr/share/man/man3 \
       -Dinstallman1dir=/usr/share/man/man1 \
       -Dinstallman3dir=/usr/share/man/man3 \
       -Dman1ext='1' \
       -Dman3ext='3pm' \
       -Dcf_by='hadron' \
       -Dcf_email='mudler@kairos.io' \
       -Dperladmin='mudler@kairos.io' \
       -Dmyhostname='hadron' \
       -Dmydomain='.hadron' \
       -Dmyuname='linux hadron' \
       -Dosvers='hadron' \
       -Ud_csh \
       -Ud_fpos64_t \
       -Ud_off64_t \
       -Dusenm \
       -Duse64bitint && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} libperl.so && \
        make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/perl && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/perl install && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install

## bison
FROM rsync AS bison
ARG JOBS
ARG MAX_LOAD
COPY --from=flex /flex/ /

COPY --from=m4 /m4/ /

COPY --from=perl /perl/ /

COPY --from=sources-downloader /sources/downloads/bison.tar.xz /sources/
RUN mkdir -p /sources && cd /sources && tar -xvf bison.tar.xz && mv bison-* bison && cd bison && mkdir -p /bison && ./configure ${COMMON_CONFIGURE_ARGS} --disable-dependency-tracking --infodir=/usr/share/info --mandir=/usr/share/man --prefix=/usr --disable-static --enable-shared && \
    make -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/bison install && make -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install

## bash
FROM readline AS bash
ARG JOBS
ARG MAX_LOAD
COPY --from=bison /bison /
COPY --from=flex /flex /

COPY ./files/bash/bashrc /sources/bashrc
COPY ./files/bash/profile-bashrc.sh /sources/profile-bashrc.sh
COPY --from=sources-downloader /sources/downloads/bash /sources/bash
# If NON_INTERACTIVE_LOGIN_SHELLS is defined, all login shells read the
# startup files, even if they are not interactive.
# This makes something like ssh user@host 'command' work as expected, otherwise you would get
# an error saying that its not a tty
# bash_cv_getcwd_malloc=yes avoids bash using its own getcwd which is broken under overlays
# bash_cv_job_control_missing=no avoids bash thinking that job control is missing in some environments
# bash_cv_sys_named_pipes=no avoids bash thinking that named pipes are broken in some environments
# bash_cv_printf_a_format=yes avoids issues with bash printf implementation
# This settings are enabled by a test which doesnt run when cross compiling so we have to enable them manually
ENV CFLAGS="${CFLAGS} -DNON_INTERACTIVE_LOGIN_SHELLS -DSSH_SOURCE_BASHRC"
RUN mkdir -p /bash
WORKDIR /sources/bash
RUN CFLAGS="${CFLAGS}" ./configure --quiet ${COMMON_CONFIGURE_ARGS} \
    --build=${BUILD} \
    --host=${TARGET} \
    --prefix=/usr \
    --bindir=/bin \
    --mandir=/usr/share/man \
    --infodir=/usr/share/info \
    --disable-nls \
    --enable-readline \
    --without-bash-malloc \
    --with-installed-readline \
    bash_cv_getcwd_malloc=yes \
    bash_cv_job_control_missing=nomissing \
    bash_cv_sys_named_pipes=nomissing \
    bash_cv_printf_a_format=yes
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} y.tab.c && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} builtins/libbuiltins.a && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}}
RUN mkdir -p /bash/etc/bash
RUN install -Dm644  /sources/bashrc /bash/etc/bash.bashrc
RUN install -Dm644  /sources/profile-bashrc.sh /bash/etc/profile.d/00-bashrc.sh
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/bash install && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install

## libcap
FROM bash AS libcap
ARG JOBS
ARG MAX_LOAD
COPY --from=sources-downloader /sources/downloads/libcap.tar.xz /sources/

RUN mkdir -p /sources && cd /sources && tar -xf libcap.tar.xz && mv libcap-* libcap && \
    cd libcap && mkdir -p /libcap && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} BUILD_CC=gcc CC="${CC:-gcc}" && \
    make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/libcap PAM_LIBDIR=/lib prefix=/usr SBINDIR=/sbin lib=lib RAISE_SETFCAP=no GOLANG=no install && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} GOLANG=no PAM_LIBDIR=/lib lib=lib prefix=/usr SBINDIR=/sbin RAISE_SETFCAP=no install

## openssl
FROM rsync AS openssl-no-fips
ARG JOBS
ARG MAX_LOAD
COPY --from=perl /perl/ /

COPY --from=zlib /zlib/ /

COPY --from=sources-downloader /sources/downloads/openssl.tar.gz /sources/
WORKDIR /sources
RUN tar -xf openssl.tar.gz && mv openssl-* openssl
WORKDIR /sources/openssl
RUN ./Configure --prefix=/usr         \
    --openssldir=/etc/ssl \
    --libdir=lib          \
    shared zlib-dynamic \
    no-ssl3 no-weak-ssl-ciphers no-comp \
    no-md2 no-md4 no-mdc2 no-whirlpool \
    no-rc2 no-rc4 no-idea no-seed no-cast no-bf \
    no-tests no-unit-test no-external-tests no-docs \
    no-ui-console no-afalgeng no-capieng
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/openssl 2>&1
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/openssl install_sw install_ssldirs && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install_sw install_ssldirs

FROM rsync AS openssl-fips

ARG JOBS
ARG MAX_LOAD
COPY --from=perl /perl/ /

COPY --from=zlib /zlib/ /

COPY --from=sources-downloader /sources/downloads/openssl-fips.tar.gz /sources/
WORKDIR /sources
RUN tar -xf openssl-fips.tar.gz && rm openssl-fips.tar.gz && mv openssl-* openssl-fips
WORKDIR /sources/openssl-fips
RUN ./Configure --prefix=/usr         \
    --openssldir=/etc/ssl \
    --libdir=lib          \
    enable-fips \
    enable-ktls \
    shared \
    no-async \
    no-comp \
    no-idea \
    no-mdc2 \
    no-rc5 \
    no-ec2m \
    no-ssl3 \
    no-seed \
    no-weak-ssl-ciphers \
    zlib-dynamic \
     2>&1
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/openssl 2>&1
RUN ./util/wrap.pl -fips apps/openssl list -provider-path providers -provider fips -providers | grep -A3 FIPS| grep -q active
RUN make -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/openssl install_sw install_ssldirs
RUN make -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/openssl install_fips
COPY ./files/openssl/openssl.cnf.fips /openssl/etc/ssl/openssl.cnf

FROM openssl-${FIPS} AS openssl

## Busybox from scratch, minimalist build for final image
## with a tiny config as we have other tools
FROM stage1 AS busybox
ARG JOBS
ARG MAX_LOAD
# Drop lto from busybox build as its causing issues in some environments
ENV CFLAGS="${CFLAGS//-flto=auto/}"

COPY --from=sources-downloader /sources/downloads/busybox.tar.bz2 /sources/
WORKDIR /sources
RUN rm -rfv busybox && tar -xf busybox.tar.bz2 && mv busybox-* busybox
WORKDIR /sources/busybox
RUN make -s distclean
COPY ./files/busybox/minimal.config .config
RUN make -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} silentoldconfig
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} CONFIG_PREFIX="/sysroot" install
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install

## coreutils
FROM rsync AS coreutils
ARG JOBS
ARG MAX_LOAD
COPY --from=openssl /openssl/ /

COPY --from=libcap /libcap /libcap
RUN rsync -aHAX --keep-dirlinks  /libcap/. /

COPY --from=perl /perl/ /

COPY --from=sources-downloader /sources/downloads/coreutils.tar.xz /sources/
RUN cd /sources && \
    tar -xf coreutils.tar.xz && mv coreutils-* coreutils && \
    cd coreutils && mkdir -p /coreutils && FORCE_UNSAFE_CONFIGURE=1 ./configure ${COMMON_CONFIGURE_ARGS} \
    --prefix=/usr \
    --bindir=/bin \
    --sysconfdir=/etc \
    --mandir=/usr/share/man \
    --infodir=/usr/share/info \
    --disable-nls \
    --enable-install-program=hostname,su,env \
    --enable-single-binary=symlinks \
    --enable-single-binary-exceptions=env,fmt,sha512sum \
    --with-openssl \
    --disable-dependency-tracking && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/coreutils && \
    make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/coreutils install

## findutils
FROM stage1 AS findutils
ARG JOBS
ARG MAX_LOAD
COPY --from=sources-downloader /sources/downloads/findutils.tar.xz /sources/
RUN cd /sources && \
    tar -xf findutils.tar.xz && mv findutils-* findutils && \
    cd findutils && mkdir -p /findutils && ./configure ${COMMON_CONFIGURE_ARGS} --disable-nls --disable-dependency-tracking && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/findutils && \
    make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/findutils install && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install

## grep
FROM stage1 AS grep
ARG JOBS
ARG MAX_LOAD
COPY --from=sources-downloader /sources/downloads/grep.tar.xz /sources/
RUN cd /sources && \
    tar -xf grep.tar.xz && mv grep-* grep && \
    cd grep && mkdir -p /grep && ./configure ${COMMON_CONFIGURE_ARGS} --disable-dependency-tracking && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/grep && \
    make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/grep install && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install

## tzdata: the IANA time zone database, compiled into /usr/share/zoneinfo.
## zic comes from tzcode and runs only here, at build time; the image ships
## the compiled zones and the zone tables, not zic. `-b fat` keeps the
## pre-2019 TZif layout that readers which do not understand the slim format
## need. `-L /dev/null` skips leap seconds, so no right/ zones. The zone
## tables are what tzselect and the Kairos installer list zones from.
## See kairos-io/kairos#5528.
FROM stage1 AS tzdata
ARG JOBS
ARG MAX_LOAD
ARG TZCODE_VERSION=2026f
COPY --from=sources-downloader /sources/downloads/tzcode.tar.gz /sources/
COPY --from=sources-downloader /sources/downloads/tzdata.tar.gz /sources/
RUN mkdir -p /sources/tz && cd /sources/tz && \
    tar -xf ../tzcode.tar.gz && tar -xf ../tzdata.tar.gz && \
    make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} CC=gcc VERSION=${TZCODE_VERSION} zic && \
    mkdir -p /tzdata/usr/share/zoneinfo && \
    for f in africa antarctica asia australasia europe northamerica \
             southamerica etcetera backward factory; do \
        ./zic -b fat -d /tzdata/usr/share/zoneinfo -L /dev/null "$f" || exit 1; \
    done && \
    cp zone1970.tab zone.tab iso3166.tab /tzdata/usr/share/zoneinfo/ && \
    test -f /tzdata/usr/share/zoneinfo/Europe/Rome && \
    test -f /tzdata/usr/share/zoneinfo/UTC

## ca-certificates
FROM rsync AS ca-certificates
ARG JOBS
ARG MAX_LOAD
COPY --from=openssl /openssl/ /

COPY --from=perl /perl/ /

COPY --from=bash /bash /bash
RUN rsync -aHAX --keep-dirlinks  /bash/. /

## readline
COPY --from=readline /readline/ /

## acl
COPY --from=acl /acl/ /

## attr
COPY --from=attr /attr/ /

## findutils
COPY --from=findutils /findutils/ /

COPY --from=sources-downloader /sources/downloads/ca-certificates.tar.bz2 /sources/

RUN mkdir -p /sources && cd /sources && tar -xf ca-certificates.tar.bz2 && mv ca-certificates-* ca-certificates && \
    cd ca-certificates && mkdir -p /ca-certificates && CC=gcc make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && \
    make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/ca-certificates install

COPY ./files/ca-certificates/post_install.sh /sources/post_install.sh
RUN bash /sources/post_install.sh

## sqlite3 
FROM rsync AS sqlite3
ARG JOBS
ARG MAX_LOAD
ENV CFLAGS="${CFLAGS//-Os/-O2} -DSQLITE_ENABLE_FTS3_PARENTHESIS -DSQLITE_ENABLE_COLUMN_METADATA -DSQLITE_SECURE_DELETE -DSQLITE_ENABLE_UNLOCK_NOTIFY 	-DSQLITE_ENABLE_RTREE 	-DSQLITE_ENABLE_GEOPOLY 	-DSQLITE_USE_URI 	-DSQLITE_ENABLE_DBSTAT_VTAB 	-DSQLITE_SOUNDEX 	-DSQLITE_MAX_VARIABLE_NUMBER=250000"

COPY --from=sources-downloader /sources/downloads/sqlite3.tar.gz /sources/
# remove lto flag from sqlite as it causes issues with linking later
ENV COMMON_CONFIGURE_ARGS="${COMMON_CONFIGURE_ARGS//--enable-lto/}"
RUN mkdir -p /sources && cd /sources && tar -xf sqlite3.tar.gz && \
    mv sqlite-* sqlite3 && \
    cd sqlite3 && mkdir -p /sqlite3 && ./configure ${COMMON_CONFIGURE_ARGS} \
		--enable-threadsafe \
		--enable-session \
		--enable-static \
		--enable-fts3 \
		--enable-fts4 \
		--enable-fts5 \
		--soname=legacy && \
    make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && \
    make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/sqlite3 install && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install

## curl
FROM rsync AS curl
ARG JOBS
ARG MAX_LOAD
COPY --from=ca-certificates /ca-certificates/ /

COPY --from=openssl /openssl/ /

COPY --from=zstd /zstd/ /

COPY --from=sources-downloader /sources/downloads/curl.tar.gz /sources/

RUN mkdir -p /sources && cd /sources && tar -xf curl.tar.gz && mv curl-* curl && \
    cd curl && mkdir -p /curl && ./configure ${COMMON_CONFIGURE_ARGS} --disable-dependency-tracking --enable-ipv6 \
    --enable-unix-sockets \
    --enable-static \
    --without-libidn2 \
    --with-ca-bundle=/etc/ssl/certs/ca-certificates.crt \
    --with-ca-path=/etc/ssl/certs \
    --with-zsh-functions-dir \
    --with-fish-functions-dir \
    --disable-ldap \
    --with-pic \
    --enable-websockets \
    --without-libssh2 \
    --with-ssl \
    --with-nghttp2 \
    --disable-ldap \
    --with-pic \
    --without-libpsl \
    --without-libssh2 && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/curl && \
    make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/curl install && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install

FROM rsync AS libffi
ARG JOBS
ARG MAX_LOAD
COPY --from=sources-downloader /sources/downloads/libffi.tar.gz /sources/
RUN mkdir -p /libffi
WORKDIR /sources
RUN tar -xf libffi.tar.gz && mv libffi-* libffi
WORKDIR /sources/libffi
# --disable-multi-os-directory makes sure we dont install the libs under /usr/lib64
# https://github.com/libffi/libffi/issues/127
RUN ./configure ${COMMON_CONFIGURE_ARGS} --disable-docs --libdir=/usr/lib --disable-multi-os-directory
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install DESTDIR=/libffi

## python
FROM rsync AS python-build
ARG JOBS
ARG MAX_LOAD
COPY --from=openssl /openssl/ /

COPY --from=bash /bash /bash
RUN rsync -aHAX --keep-dirlinks  /bash/. /

COPY --from=zlib /zlib/ /

COPY --from=readline /readline/ /

COPY --from=pkgconfig /pkgconfig/ /

COPY --from=libffi /libffi/ /

COPY --from=sources-downloader /sources/downloads/Python.tar.xz /sources/

# The install step compiles every .py into a .pyc with the python it just built. A
# .pyc stores sets and frozensets in iteration order, which follows the string hash,
# and that hash is seeded at random on every start, so the same source gave
# different .pyc bytes on every build. A fixed seed makes them reproducible.
ENV PYTHONHASHSEED=0

RUN rm /bin/sh && ln -s /bin/bash /bin/sh && mkdir -p /sources && cd /sources && tar -xf Python.tar.xz && mv Python-* python && \
    cd python && mkdir -p /python
WORKDIR /sources/python
RUN ./configure --quiet --prefix=/usr \
    --enable-ipv6 \
    --enable-loadable-sqlite-extensions \
    --enable-shared \
    --with-ensurepip=install \
    --with-computed-gotos \
    --disable-test-modules \
    --with-dbmliborder=gdbm:ndbm
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/python
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/python install
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install 2>&1


## util-linux
FROM bash AS util-linux
WORKDIR /sources
COPY --from=sources-downloader /sources/downloads/util-linux.tar.xz /sources/
RUN tar -xf util-linux.tar.xz && mv util-linux-* util-linux
WORKDIR /sources/util-linux
RUN ./configure ${COMMON_CONFIGURE_ARGS} --disable-dependency-tracking  --prefix=/usr \
    --libdir=/usr/lib \
    --disable-silent-rules \
    --enable-newgrp \
    --disable-uuidd \
    --disable-liblastlog2 \
    --disable-nls \
    --disable-kill \
    --disable-chfn-chsh \
    --with-vendordir=/usr/lib \
    --enable-fs-paths-extra=/usr/sbin \
    --disable-pam-lastlog2 \
    --disable-asciidoc \
    --disable-poman \
    --disable-minix \
    --disable-cramfs \
    --disable-bfs \
    --without-python \
    --with-sysusersdir=/usr/lib/sysusers.d/
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/util-linux
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/util-linux install


## gperf
FROM stage1 AS gperf
ARG JOBS
ARG MAX_LOAD
COPY --from=sources-downloader /sources/downloads/gperf.tar.gz /sources/
RUN cd /sources && \
    tar -xf gperf.tar.gz && mv gperf-* gperf && \
    cd gperf && mkdir -p /gperf && ./configure ${COMMON_CONFIGURE_ARGS} --disable-dependency-tracking --prefix=/usr && \
    make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} BUILD_CC=gcc CC="${CC:-gcc}" lib=lib prefix=/usr GOLANG=no DESTDIR=/gperf && \
    make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/gperf install && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install

FROM stage1 AS hadron-splash
WORKDIR /sources/hadron
COPY files/hadron-splash/main.c .
COPY files/hadron-splash/Makefile .
RUN make hadron-splash
RUN mkdir -p /hadron-splash && mv hadron-splash /hadron-splash

## libseccomp for k8s stuff mainly
FROM rsync AS libseccomp
ARG JOBS
ARG MAX_LOAD
COPY --from=gperf /gperf/ /
COPY --from=sources-downloader /sources/downloads/libseccomp.tar.gz /sources/
RUN mkdir -p /libseccomp
WORKDIR /sources
RUN tar -xf libseccomp.tar.gz && mv libseccomp-* libseccomp
WORKDIR /sources/libseccomp
RUN ./configure ${COMMON_CONFIGURE_ARGS}
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install DESTDIR=/libseccomp


## expat
FROM bash AS expat
ARG JOBS
ARG MAX_LOAD
## Force bash as shell otherwise it defaults to /bin/sh and fails
RUN rm /bin/sh && ln -s /bin/bash /bin/sh
COPY --from=sources-downloader /sources/downloads/expat.tar.gz /sources/
RUN mkdir -p /expat
WORKDIR /sources
RUN tar -xf expat.tar.gz && mv expat-* expat
WORKDIR /sources/expat
RUN bash ./configure ${COMMON_CONFIGURE_ARGS}
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install DESTDIR=/expat

FROM stage0 AS gdb-stage0
ARG JOBS
ARG MAX_LOAD
RUN mkdir -p /gdb
WORKDIR /sources
COPY --from=sources-downloader /sources/downloads/gdb.tar.gz .
COPY --from=sources-downloader /sources/downloads/gmp.tar.bz2 .
COPY --from=sources-downloader /sources/downloads/mpfr.tar.bz2 .
COPY --from=sources-downloader /sources/downloads/mpc.tar.xz .
COPY --from=expat /expat /
COPY --from=python-build /python /

RUN tar -xf gmp.tar.bz2
RUN tar -xf mpfr.tar.bz2
RUN tar -xf gdb.tar.gz && mv gdb-* gdb
RUN tar -xf mpc.tar.xz
RUN mv -v mpfr-* gdb/mpfr
RUN mv -v gmp-* gdb/gmp
RUN mv -v mpc-* gdb/mpc
WORKDIR /sources/gdb
RUN ./configure --quiet ${COMMON_CONFIGURE_ARGS} \
    --host=${TARGET}  AR=${TARGET}-ar RANLIB=${TARGET}-ranlib NM=${TARGET}-nm CC=${TARGET}-gcc LD=${TARGET}-ld STRIP=${TARGET}-strip \
    --with-sysroot=/ \
    --disable-nls \
    --with-libexpat-prefix=/usr \
    --disable-multilib
RUN make -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}}
RUN make -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/gdb install install-gdbserver


## dbus first pass without systemd support so we can build systemd afterwards
FROM python-build AS dbus
ARG JOBS
ARG MAX_LOAD
COPY --from=expat /expat/ /
COPY --from=pkgconfig /pkgconfig/ /
COPY --from=libcap /libcap /libcap
RUN rsync -aHAX --keep-dirlinks  /libcap/. /
COPY --from=sources-downloader /sources/downloads/dbus.tar.xz /sources/
# install target
RUN mkdir -p /dbus
WORKDIR /sources
RUN pip3 install meson ninja
RUN tar -xf dbus.tar.xz && mv dbus-* dbus
WORKDIR /sources/dbus
RUN meson setup buildDir ${COMMON_MESON_FLAGS}
RUN DESTDIR=/dbus ninja -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} -C buildDir install


# first pam build so we can build systemd against it
FROM python-build AS pam
ARG JOBS
ARG MAX_LOAD
COPY --from=pkgconfig /pkgconfig/ /
COPY --from=openssl /openssl/ /
COPY --from=readline /readline/ /
COPY --from=bash /bash /bash
RUN rsync -aHAX --keep-dirlinks  /bash/. /
COPY --from=util-linux /util-linux /util-linux
RUN rsync -aHAX --keep-dirlinks  /util-linux/. /
COPY --from=libcap /libcap /libcap
RUN rsync -aHAX --keep-dirlinks  /libcap/. /
COPY --from=sources-downloader /sources/downloads/pam.tar.xz /sources/
RUN mkdir -p /pam
WORKDIR /sources
RUN tar -xf pam.tar.xz && mv Linux-PAM-* linux-pam
WORKDIR /sources/linux-pam
RUN pip3 install meson ninja
RUN meson setup buildDir ${COMMON_MESON_FLAGS}
RUN DESTDIR=/pam ninja -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} -C buildDir install
COPY files/pam/* /pam/etc/pam.d/


# shadow-base only deps
FROM rsync AS shadow-base
COPY --from=pkgconfig /pkgconfig/ /
COPY --from=readline /readline/ /
COPY --from=bash /bash /bash
RUN rsync -aHAX --keep-dirlinks  /bash/. /
COPY --from=libcap /libcap /libcap
RUN rsync -aHAX --keep-dirlinks  /libcap/. /


# Shadow with PAM support, no systemd
FROM shadow-base AS shadow
ARG JOBS
ARG MAX_LOAD
COPY --from=pam /pam/ /
COPY --from=sources-downloader /sources/downloads/shadow.tar.xz /sources/
RUN mkdir -p /shadow
WORKDIR /sources
RUN tar -xf shadow.tar.xz && mv shadow-* shadow
WORKDIR /sources/shadow
# --disable-logind disables building with systemd logind support. This is for the base shadow build without systemd
RUN ./configure ${COMMON_CONFIGURE_ARGS} --sysconfdir=/etc --without-libbsd --disable-nls --disable-logind
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} exec_prefix=/usr pamddir= install DESTDIR=/shadow && make exec_prefix=/usr pamddir= -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install


## openssh
## TODO: if we want a separate user for sshd we can drop a file onto /usr/lib/sysusers.d/sshd.conf
## with:
# u sshd - "sshd priv user"
## And enable --with-privsep-user=sshd during configure
FROM rsync AS openssh
ARG JOBS
ARG MAX_LOAD
COPY --from=openssl /openssl/ /

COPY --from=zlib /zlib/ /

COPY --from=pam /pam/ /

COPY --from=shadow /shadow /shadow

COPY --from=sources-downloader /sources/downloads/openssh.tar.gz /sources/

RUN mkdir -p /openssh
WORKDIR /sources
RUN tar -xf openssh.tar.gz && mv openssh-* openssh

WORKDIR /sources/openssh
RUN ./configure ${COMMON_CONFIGURE_ARGS} \
    --prefix=/usr \
    --sysconfdir=/etc/ssh \
    --libexecdir=/usr/lib/ssh \
    --datadir=/usr/share/openssh \
    --with-privsep-path=/var/empty \
    --with-privsep-user=nobody \
    --with-md5-passwords \
    --with-ssl-engine \
    --with-pam --disable-lastlog --disable-utmp --disable-wtmp --disable-utmpx --disable-wtmpx

RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}}
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/openssh install
## Provide the proper files and dirs for sshd to run properly with systemd
COPY files/systemd/sshd.service /openssh/usr/lib/systemd/system/sshd.service
COPY files/systemd/sshkeygen.service /openssh/usr/lib/systemd/system/sshkeygen.service
# Add sshd_config.d dir for dropping extra configs. Hardening (PrintMotd,
# PermitRootLogin, Ciphers/MACs/KexAlgorithms/HostKeyAlgorithms,
# session/login policy, banner) is owned by kairos-init's
# /etc/ssh/sshd_config.d/05-kairos-hardening.conf. Hadron ships nothing
# here except the FIPS crypto override (02-hadron-fips.conf, copied later
# in the full-image-merge-fips target) so that FIPS images pin the
# FIPS-validated crypto subset before kairos-init's non-FIPS list.
# The Include must be the first line: sshd keeps the first value it reads,
# and the upstream sshd_config sets AuthorizedKeysFile, so an Include at
# the end lets the main file win over every drop-in for that keyword.
# UsePAM yes is the default in sshd_config; drop-ins may override. sshd is
# built --with-pam but upstream defaults to UsePAM no, so without this PAM
# only runs on images where kairos-init adds its own drop-in.
RUN mkdir -p /openssh/etc/ssh/sshd_config.d
RUN { echo "# Include drop-in configs from sshd_config.d directory"; \
      echo "Include sshd_config.d/*.conf"; \
      cat /openssh/etc/ssh/sshd_config; } > /tmp/sshd_config && \
    cat /tmp/sshd_config > /openssh/etc/ssh/sshd_config && rm /tmp/sshd_config && \
    sed -i 's/^#UsePAM no$/UsePAM yes/' /openssh/etc/ssh/sshd_config && \
    grep -qx 'UsePAM yes' /openssh/etc/ssh/sshd_config


## xz and liblzma
FROM rsync AS xz
ARG JOBS
ARG MAX_LOAD
COPY --from=sources-downloader /sources/downloads/xz.tar.gz /sources/
RUN mkdir -p /xz
WORKDIR /sources
RUN tar -xf xz.tar.gz && mv xz-* xz
WORKDIR /sources/xz
RUN ./configure ${COMMON_CONFIGURE_ARGS} --disable-nls --disable-doc --enable-small --disable-scripts
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install DESTDIR=/xz && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install

# gzip at least for the toolchain
FROM rsync AS gzip
ARG JOBS
ARG MAX_LOAD
COPY --from=sources-downloader /sources/downloads/gzip.tar.xz /sources/
RUN mkdir -p /gzip
WORKDIR /sources
RUN tar -xf gzip.tar.xz && mv gzip-* gzip
WORKDIR /sources/gzip
## gzip 1.15 moved "gzip.h" above the system headers in gzip.c, so its
## `#define head (prev+WSIZE)` now rewrites the four `struct _aarch64_ctx head`
## members that musl declares in the aarch64 <signal.h>, and gzip.o stops
## compiling for arm64. Include <signal.h> before gzip.h.
##
## Reported upstream on bug-gzip:
##   https://lists.gnu.org/archive/html/bug-gzip/2026-09/msg00031.html
## Drop this whole block once a gzip release carries the upstream fix, that is
## once gzip.c stops including "gzip.h" ahead of the system headers. The grep
## in front of the sed asserts the anchor is still there and fails the build if
## a release moves or renames it, so this cannot become a silent no-op.
RUN grep -q '^#include "gzip\.h"' gzip.c \
    && sed -i '/^#include "gzip\.h"/i #include <signal.h>' gzip.c
RUN ./configure ${COMMON_CONFIGURE_ARGS} --disable-dependency-tracking
RUN make -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}}
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && make install DESTDIR=/gzip


## kmod so modprobe, insmod, lsmod, modinfo, rmmod are available
FROM python-build AS kmod
ARG JOBS
ARG MAX_LOAD
## we need liblzma from xz to build
COPY --from=xz /xz/ /

## Override ln so the install works
COPY --from=coreutils /coreutils /coreutils
RUN rsync -aHAX --keep-dirlinks  /coreutils/. /

COPY --from=libcap /libcap /libcap
RUN rsync -aHAX --keep-dirlinks  /libcap/. /


COPY --from=sources-downloader /sources/downloads/kmod.tar.gz /sources/
RUN mkdir -p /kmod
WORKDIR /sources
RUN tar -xf kmod.tar.gz && mv kmod-* kmod
WORKDIR /sources/kmod
RUN pip3 install meson ninja
RUN meson setup buildDir ${COMMON_MESON_FLAGS} -Dmanpages=false
RUN DESTDIR=/kmod ninja -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} -C buildDir install && ninja -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} -C buildDir install


## autoconf
FROM rsync AS autoconf
ARG JOBS
ARG MAX_LOAD
COPY --from=m4 /m4/ /


COPY --from=perl /perl/ /

COPY --from=sources-downloader /sources/downloads/autoconf.tar.xz /sources/

RUN mkdir -p /sources && cd /sources && tar -xvf autoconf.tar.xz && mv autoconf-* autoconf && \
    cd autoconf && mkdir -p /autoconf && ./configure ${COMMON_CONFIGURE_ARGS} --prefix=/usr && make DESTDIR=/autoconf && \
    make -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/autoconf install && make -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install


## automake
FROM rsync AS automake
ARG JOBS
ARG MAX_LOAD
COPY --from=perl /perl/ /

COPY --from=autoconf /autoconf/ /

COPY --from=m4 /m4/ /

COPY --from=sources-downloader /sources/downloads/automake.tar.xz /sources/

RUN mkdir -p /sources && cd /sources && tar -xvf automake.tar.xz && mv automake-* automake && \
    cd automake && mkdir -p /automake && ./configure ${COMMON_CONFIGURE_ARGS} --prefix=/usr && make DESTDIR=/automake && \
    make -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/automake install && make -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install


## libtool
FROM rsync AS libtool
ARG JOBS
ARG MAX_LOAD
COPY --from=m4 /m4/ /

COPY --from=sources-downloader /sources/downloads/libtool.tar.xz /sources/

RUN mkdir -p /sources && cd /sources && tar -xvf libtool.tar.xz && mv libtool-* libtool && cd libtool && mkdir -p /libtool && sed -i \
-e "s|test-funclib-quote.sh||" \
-e "s|test-option-parser.sh||" \
gnulib-tests/Makefile.in && ./configure ${COMMON_CONFIGURE_ARGS} --disable-dependency-tracking --prefix=/usr --disable-static --enable-shared && \
    make -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/libtool install && make -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install


FROM rsync AS patch
ARG JOBS
ARG MAX_LOAD
COPY --from=autoconf /autoconf/ /
COPY --from=automake /automake/ /
COPY --from=m4 /m4/ /
COPY --from=perl /perl/ /
COPY --from=sources-downloader /sources/downloads/patch.tar.gz /sources/
WORKDIR /sources
RUN tar -xvf patch.tar.gz && mv patch-* patch
WORKDIR /sources/patch
RUN ./configure ${COMMON_CONFIGURE_ARGS} --disable-dependency-tracking --prefix=/usr
RUN make -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}}
RUN make -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/patch install

## fts
## fts is only needed to build dracut as it needs libfts.so
## This is only needed during build time so we can drop it later
FROM rsync AS fts
ARG JOBS
ARG MAX_LOAD
ENV CFLAGS="$CFLAGS -fPIC"

COPY --from=autoconf /autoconf/ /

COPY --from=automake /automake/ /

COPY --from=m4 /m4/ /

COPY --from=perl /perl/ /

COPY --from=libtool /libtool/ /

COPY --from=pkgconfig /pkgconfig/ /

COPY --from=sources-downloader /sources/downloads/musl-fts.tar.gz /sources/

RUN mkdir -p /sources && cd /sources && tar -xvf musl-fts.tar.gz && mv musl-fts-* fts && cd fts && mkdir -p /fts && ./bootstrap.sh && ./configure ${COMMON_CONFIGURE_ARGS} --disable-dependency-tracking --prefix=/usr --disable-static --enable-shared --localstatedir=/var --mandir=/usr/share/man  --sysconfdir=/etc  && \
    make -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/fts install && make -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install &&  cp musl-fts.pc /fts/usr/lib/pkgconfig/libfts.pc

## libelf is the only part from elfutils that we need to build the kernel
# basically gelf.h and elf.h
FROM rsync AS libelf
ARG JOBS
ARG MAX_LOAD

COPY --from=sources-downloader /sources/downloads/libelf.tar.gz /sources/

WORKDIR /sources
RUN tar -xf libelf.tar.gz && mv libelf-* libelf
WORKDIR /sources/libelf
RUN make -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} PREFIX=/usr DESTDIR=/libelf
RUN make -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} PREFIX=/usr DESTDIR=/libelf install-headers install-shared


## argp-standalone — provides argp_parse for musl (required by elfutils configure)
FROM rsync AS argp
ARG JOBS
ARG MAX_LOAD
# LTO stripped: libargp.a is linked into elfutils libdw.so, and its bundled -Werror=stack-usage=
# fires during ltrans re-compile of argp-help.c. Build argp without LTO so consumers can link cleanly.
ENV CFLAGS="-Os -pipe -fomit-frame-pointer -fno-unroll-loops -fno-asynchronous-unwind-tables -ffunction-sections -fdata-sections"
COPY --from=sources-downloader /sources/downloads/argp-standalone.tar.gz /sources/
WORKDIR /sources
RUN tar -xf argp-standalone.tar.gz && mv argp-standalone-* argp
WORKDIR /sources/argp
# This stage compiles the sources directly instead of running argp-standalone's
# own configure, so nothing ever writes the config.h that the sources include
# behind HAVE_CONFIG_H. Up to 1.4.1 that cost nothing. From 1.5.0 two of the
# defines configure would have supplied are load-bearing:
#   HAVE_UNISTD_H  argp-parse.c and argp-fmtstream.h moved their <unistd.h>
#                  include behind this guard, and 1.4.1 included it
#                  unconditionally. Without it getpid() and sleep() are
#                  implicitly declared, which current gcc rejects.
#   UNUSED         argp-parse.c:178 now writes `char* arg UNUSED` in a
#                  parameter list. config.h defines the macro; with no
#                  definition the declaration is a syntax error.
# Pass both the way configure would. On 1.4.1 they are inert: it includes
# <unistd.h> unconditionally and never names UNUSED.
RUN gcc ${CFLAGS} -fPIC -I. \
      -DHAVE_UNISTD_H=1 -DUNUSED='__attribute__((__unused__))' \
      -c argp-ba.c argp-eexst.c argp-fmtstream.c argp-help.c argp-parse.c argp-pv.c argp-pvh.c && \
    gcc-ar rcs libargp.a argp-ba.o argp-eexst.o argp-fmtstream.o argp-help.o argp-parse.o argp-pv.o argp-pvh.o && \
    mkdir -p /argp/usr/lib /argp/usr/include && \
    cp libargp.a /argp/usr/lib/libargp.a && \
    cp libargp.a /usr/lib/libargp.a && \
    cp argp.h /argp/usr/include/argp.h && \
    cp argp.h /usr/include/argp.h

## musl-obstack — provides obstack functions for musl (required by elfutils configure)
FROM rsync AS obstack
ARG JOBS
ARG MAX_LOAD
ENV CFLAGS="$CFLAGS -fPIC"
COPY --from=autoconf /autoconf/ /
COPY --from=automake /automake/ /
COPY --from=m4 /m4/ /
COPY --from=perl /perl/ /
COPY --from=libtool /libtool/ /
COPY --from=pkgconfig /pkgconfig/ /
COPY --from=sources-downloader /sources/downloads/musl-obstack.tar.gz /sources/
RUN mkdir -p /sources && cd /sources && tar -xf musl-obstack.tar.gz && mv musl-obstack-* obstack && \
    cd obstack && ./bootstrap.sh && \
    ./configure ${COMMON_CONFIGURE_ARGS} --disable-dependency-tracking --prefix=/usr --localstatedir=/var --sysconfdir=/etc && \
    make -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/obstack install && make -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install

## elfutils — provides libdw (DWARF library) and libelf needed by pahole/dwarves for BTF generation
FROM fts AS elfutils
ARG JOBS
ARG MAX_LOAD
# elfutils must NOT use LTO: lto-wrapper re-invokes make with elfutils' own -Werror=stack-usage=
# which causes argp-help.c to fail with "stack usage might be unbounded".
# Docker ENV does not support bash ${VAR//pat/sub} substitution, so set flags directly.
ENV CFLAGS="-Os -pipe -fomit-frame-pointer -fno-unroll-loops -fno-asynchronous-unwind-tables -ffunction-sections -fdata-sections"
ENV LDFLAGS="-Wl,--gc-sections -Wl,--as-needed"
COPY --from=argp /argp/ /
COPY --from=obstack /obstack/ /
COPY --from=zlib /zlib/ /
COPY --from=sources-downloader /sources/downloads/elfutils.tar.bz2 /sources/
RUN mkdir -p /elfutils
WORKDIR /sources
RUN tar -xf elfutils.tar.bz2 && mv elfutils-* elfutils
WORKDIR /sources/elfutils
RUN ./configure ${COMMON_CONFIGURE_ARGS} \
    --disable-lto \
    --without-bzlib \
    --without-lzma \
    --disable-debuginfod \
    --disable-libdebuginfod \
    --disable-nls
RUN make -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} -C lib && \
    make -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} -C libelf && \
    make -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} -C libcpu && \
    make -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} -C libebl && \
    make -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} -C backends && \
    make -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} -C libdwelf && \
    make -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} -C libdwfl && \
    make -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} -C libdwfl_stacktrace && \
    make -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} -C libdw && \
    make -C libelf install DESTDIR=/elfutils && \
    make -C backends install DESTDIR=/elfutils && \
    make -C libdw install DESTDIR=/elfutils && \
    make -C libdwfl install DESTDIR=/elfutils && \
    make -C libdwelf install DESTDIR=/elfutils && \
    install -Dm644 version.h /elfutils/usr/include/elfutils/version.h
# libbpf's pkg-config file lists libelf as a dependency; ship libelf.pc / libdw.pc so
# pkg_check_modules(libbpf) succeeds in downstream stages (pahole).
RUN install -Dm644 config/libelf.pc /elfutils/usr/lib/pkgconfig/libelf.pc && \
    install -Dm644 config/libdw.pc  /elfutils/usr/lib/pkgconfig/libdw.pc
RUN rm -rf /elfutils/usr/share


FROM rsync AS diffutils
ARG JOBS
ARG MAX_LOAD
RUN mkdir -p /diffutils
COPY --from=sources-downloader /sources/downloads/diffutils.tar.xz /sources/
COPY --from=perl /perl/ /
WORKDIR /sources
RUN tar xf diffutils.tar.xz && mv diffutils-* diffutils
WORKDIR /sources/diffutils
# define nullptr for older gcc versions
ENV CFLAGS="${CFLAGS:-} -Dnullptr=NULL"
# Set HOST to TARGET for cross compiling to avoid it trying to run tests
RUN ./configure ${COMMON_CONFIGURE_ARGS} --disable-dependency-tracking --prefix=/usr --libdir=/usr/lib --host=${HOST}
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} BUILD_CC=gcc CC="${CC:-gcc}" lib=lib prefix=/usr GOLANG=no DESTDIR=/diffutils
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/diffutils install
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install

FROM rsync AS libkcapi
ARG JOBS
ARG MAX_LOAD
COPY --from=autoconf /autoconf/ /
COPY --from=automake /automake/ /
COPY --from=libtool /libtool/ /
COPY --from=m4 /m4/ /
COPY --from=perl /perl/ /
COPY --from=pkgconfig /pkgconfig/ /
COPY --from=openssl /openssl/ /
COPY --from=coreutils /coreutils /coreutils
RUN rsync -aHAX --keep-dirlinks  /coreutils/. /
COPY --from=libcap /libcap /libcap
RUN rsync -aHAX --keep-dirlinks  /libcap/. /
COPY --from=sources-downloader /sources/downloads/libkcapi.tar.gz /sources/
RUN mkdir -p /libkcapi
WORKDIR /sources
RUN tar -xf libkcapi.tar.gz && mv libkcapi-* libkcapi
WORKDIR /sources/libkcapi
RUN autoreconf -i
RUN ./configure ${COMMON_CONFIGURE_ARGS} --disable-dependency-tracking --prefix=/usr --disable-static --enable-shared --disable-werror --enable-kcapi-hasher --disable-lib-kdf --disable-lib-sym --disable-lib-aead --disable-lib-rng
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install LIBDIR=lib BINDIR=/bin DESTDIR=/libkcapi
RUN ln -s kcapi-hasher /libkcapi/usr/bin/sha512hmac
RUN rm -Rf /libkcapi/usr/share /libkcapi/usr/lib/pkgconfig /libkcapi/usr/include /libkcapi/usr/libexec /libkcapi/usr/lib/*.la

# TODO: Once a new jsonc version is released (0.19) they will have meson support
# which means we can drop cmake buiilding which is very slow and heavy
FROM rsync AS cmake
ARG JOBS
ARG MAX_LOAD
# Disable lto for cmake as it gives us nothing but issues
ENV CFLAGS="${CFLAGS//-flto=auto/}"
ENV LDFLAGS="${LDFLAGS//-flto=auto/}"
COPY --from=curl /curl/ /
COPY --from=openssl /openssl/ /
COPY --from=sources-downloader /sources/downloads/cmake.tar.gz /sources/

RUN mkdir -p /cmake
WORKDIR /sources
RUN tar -xf cmake.tar.gz && mv cmake-* cmake
WORKDIR /sources/cmake

RUN ./bootstrap --prefix=/usr --no-debugger  --parallel=${JOBS}
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install DESTDIR=/cmake

## libbpf — required by pahole; dwarves upstream ships it as a git submodule which the
## GitHub tarball omits, so we build the standalone release and enable LIBBPF_EMBEDDED=OFF.
FROM rsync AS libbpf
ARG JOBS
ARG MAX_LOAD
COPY --from=elfutils /elfutils/ /
COPY --from=zlib /zlib/ /
COPY --from=pkgconfig /pkgconfig/ /
COPY --from=sources-downloader /sources/downloads/libbpf.tar.gz /sources/
WORKDIR /sources
RUN tar -xf libbpf.tar.gz && mv libbpf-* libbpf
WORKDIR /sources/libbpf/src
RUN mkdir -p /libbpf
RUN make -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} PREFIX=/usr LIBDIR=/usr/lib && \
    make PREFIX=/usr LIBDIR=/usr/lib DESTDIR=/libbpf install && \
    make PREFIX=/usr LIBDIR=/usr/lib DESTDIR=/libbpf install_uapi_headers
# Install into the build root too so pkg-config from the pahole stage finds it.
RUN cp -a /libbpf/usr/. /usr/

## pahole (dwarves) — required by the kernel to generate BTF from DWARF debug info
FROM fts AS pahole
ARG JOBS
ARG MAX_LOAD
COPY --from=cmake /cmake/ /
COPY --from=openssl /openssl/ /
COPY --from=elfutils /elfutils/ /
COPY --from=libbpf /libbpf/ /
COPY --from=obstack /obstack/ /
COPY --from=argp /argp/ /
COPY --from=zlib /zlib/ /
COPY --from=pkgconfig /pkgconfig/ /
COPY --from=sources-downloader /sources/downloads/dwarves.tar.gz /sources/
WORKDIR /sources
RUN tar -xf dwarves.tar.gz && mv dwarves-* dwarves
RUN mkdir -p /pahole /sources/dwarves-build
WORKDIR /sources/dwarves-build
RUN cmake ../dwarves \
      -DCMAKE_INSTALL_PREFIX=/usr \
      -DCMAKE_INSTALL_LIBDIR=lib \
      -DCMAKE_BUILD_TYPE=MinSizeRel \
      -DLIBBPF_EMBEDDED=OFF \
      -D__LIB=lib \
      && \
    make -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && \
    make install DESTDIR=/pahole
# Only pahole binary and its shared-library dependencies are needed at kernel build time.
# Remove headers and static libs to keep the layer small.
RUN rm -rf /pahole/usr/include

## kernel

# Makes tools/lib/bpf/bpf_helper_defs.h for the kernel build, see kernel-base. It
# is made from the unpatched files; kernel-base checks that the patched tree still has
# the same ones, so a kernel patch that touches either file fails the build instead
# of getting a stale header.
# It is stage1 plus a copy of the python install, not a stage on top of python-build,
# for the reason given at kernel-base: python-build sits on the rsync line, so building
# on it ties this stage to every package in that line, while a COPY --from is keyed on
# the bytes of the python it copies.
FROM stage1 AS kernel-bpf-helper-defs
COPY --from=python-build /python/ /
COPY --from=sources-downloader /sources/downloads/linux.tar.xz /sources/
WORKDIR /sources
RUN tar -xf linux.tar.xz && mv linux-* kernel
WORKDIR /sources/kernel
RUN mkdir -p /out && \
    python3 scripts/bpf_doc.py --header --file tools/include/uapi/linux/bpf.h > /out/bpf_helper_defs.h && \
    sha256sum scripts/bpf_doc.py tools/include/uapi/linux/bpf.h > /out/inputs.sha256

# The kernel build environment is stage1, the toolchain, plus the outputs of the tools
# the build runs, each one copied in with COPY --from. It is not built on rsync, as
# most stages are. Everything under `FROM rsync` is chained to the whole line
# xxhash > zstd > lz4 > attr > acl > zlib > gawk > rsync, so a new lz4 or zlib changed
# the key of the kernel build although the kernel never touches either. A COPY --from
# is keyed on the content of what it copies and not on the stage it comes from, so a
# tool that is rebuilt to the same bytes leaves the kernel cached.
# Of that line the tools here need only zlib and zstd, for libz and libzstd (readelf -d
# on every ELF file the copies bring in; musl's libc comes from stage1), and the zstd
# binary that compresses the modules. bash is merged by path because stage1's /bin is a
# symlink to usr/bin.
FROM stage1 AS kernel-base
COPY --from=bash /bash/bin/ /usr/bin/
COPY --from=bash /bash/usr/ /usr/
COPY --from=bash /bash/etc/ /etc/

COPY --from=zlib /zlib/ /

COPY --from=zstd /zstd/ /

COPY --from=readline /readline/ /

COPY --from=flex /flex/ /

COPY --from=m4 /m4/ /

COPY --from=bison /bison/ /

COPY --from=libelf /libelf/ /

COPY --from=elfutils /elfutils/ /

COPY --from=openssl /openssl/ /

COPY --from=perl /perl/ /

COPY --from=gawk /gawk/ /

COPY --from=findutils /findutils/ /

COPY --from=diffutils /diffutils/ /

COPY --from=kmod /kmod/ /

COPY --from=xz /xz/ /

COPY --from=grep /grep/ /

# pahole and its runtime dependencies (libbpf, musl-obstack, argp-standalone, musl-fts).
# Kernel Kconfig probes pahole --version at build time; missing libs would leave
# CONFIG_PAHOLE_VERSION empty and silently disable DEBUG_INFO_BTF.
# There is no python here. The kernel build needs python3 for one file, see
# kernel-bpf-helper-defs below.
COPY --from=libbpf /libbpf/ /
COPY --from=obstack /obstack/ /
COPY --from=argp /argp/ /
COPY --from=fts /fts/ /
COPY --from=pahole /pahole/ /

COPY --from=sources-downloader /sources/downloads/linux.tar.xz /sources/

RUN mkdir -p /kernel && mkdir -p /modules

WORKDIR /sources
RUN tar -xf linux.tar.xz && mv linux-* kernel

# Apply kernel patches (sorted; ignore if none).
# 0002 — resolve_btfids: copy BTF names before mutating BTF; fixes deterministic
# segfault during vmlinux BTF generation on musl (glibc mremap hides the bug).
# `set -e` is required: the exit status of a `for` loop is the status of its last
# iteration, so without it a patch that fails to apply leaves the kernel
# unpatched and the build still succeeds. The flags stay bare on purpose: this
# stage runs busybox `patch`, which rejects GNU long options such as `--batch`,
# and every other patch site in this file uses the same `patch -p1` form.
COPY ./patches/kernel-patches /sources/kernel-patches
RUN set -e; \
    cd /sources/kernel; \
    for p in /sources/kernel-patches/*.patch; do \
        [ -e "$p" ] || continue; \
        echo "Applying kernel patch: $p"; \
        patch -p1 < "$p"; \
    done

# tools/bpf/resolve_btfids, which kbuild builds for BTF, generates
# bpf_helper_defs.h with scripts/bpf_doc.py, the only thing in the kernel build that
# needs python3. Python is not part of this stage: it is a big, fast-moving build
# (its own version, libffi, zlib, readline, openssl and more), and every change to it
# changed the bytes copied in here and so rebuilt every kernel. The header is made
# from the same two files in kernel-bpf-helper-defs and put in the place make looks
# for it. It is plain text that depends on bpf.h and bpf_doc.py only, so the copy
# below is keyed on the same content whichever python made it.
COPY --from=kernel-bpf-helper-defs /out /sources/bpf-helper-defs
RUN set -e; \
    cd /sources/kernel; \
    sha256sum -c /sources/bpf-helper-defs/inputs.sha256; \
    mkdir -p tools/bpf/resolve_btfids/libbpf; \
    cp /sources/bpf-helper-defs/bpf_helper_defs.h tools/bpf/resolve_btfids/libbpf/bpf_helper_defs.h; \
    touch tools/bpf/resolve_btfids/libbpf/bpf_helper_defs.h


# The kernel configs, one stage per architecture. kernel-cloud and kernel-default
# below copy only their own file out of it with COPY --from, and that copy is keyed
# on the content of that one file. Editing default-arm64.config therefore re-keys
# the arm64 default kernel and nothing else. Copying the whole directory into
# kernel-base, as this file used to, rebuilt all kernels, for every architecture, on
# any config edit.
FROM scratch AS kernel-configs-amd64
COPY files/kernel/cloud.config /cloud.config
COPY files/kernel/default.config /default.config

FROM scratch AS kernel-configs-arm64
COPY files/kernel/cloud-arm64.config /cloud.config
COPY files/kernel/default-arm64.config /default.config

FROM scratch AS kernel-configs-riscv64
COPY files/kernel/cloud-riscv64.config /cloud.config
COPY files/kernel/default-riscv64.config /default.config

FROM kernel-configs-${TARGETARCH} AS kernel-configs-raw

# What the kernel stages read is the config without the lines a toolchain bump
# rewrites on its own: the gcc version text, the comments and the blank lines,
# see hack/normalize-kernel-config.sh. They do not change the kernel, but the
# copy below is keyed on content, so a Debian gcc package bump rebuilt every
# kernel. The files in files/kernel/ keep them, and keep the kernel version
# header, so a kernel bump still changes the key. Each kernel stage still copies
# only its own file out of this one, so editing one config re-keys one kernel.
FROM alpine-base AS kernel-configs-normalized
COPY hack/normalize-kernel-config.sh /usr/local/bin/normalize-kernel-config.sh
COPY --from=kernel-configs-raw / /raw/
RUN mkdir /out
RUN for f in /raw/*.config; do normalize-kernel-config.sh "$f" > "/out/${f##*/}"; done

FROM scratch AS kernel-configs
COPY --from=kernel-configs-normalized /out/ /

# The module signing key. The kernel trusts the certificate of this key and
# CONFIG_MODULE_SIG_ALL signs every module with it, see
# files/kernel/module-signing/README.md. The key itself reaches the kernel build
# as the BuildKit secret module-signing-key, and without one the build signs
# with the public CI key committed next to the script. A secret is not part of
# the cache key, so MODULE_SIGNING_CERT_FPR, the sha256 of the key's
# certificate, is: a kernel signed with one key is never taken from the cache
# for a build that asks for another. kernel-build checks that the key it got
# has this fingerprint.
# The fingerprint goes to kernel-build as a file, by COPY, which is keyed on
# the content. For a config that does not sign modules (riscv64) the content is
# the same whatever the key, and so is the cache key of that kernel.
FROM alpine-base AS kernel-module-signing
ARG KERNEL_TYPE
ARG MODULE_SIGNING_CERT_FPR=50b67f2a3d359189249e6cabb20aa8832b3c5dcbd0fc2ad7c221c4cf5c5de973
COPY --from=kernel-configs /${KERNEL_TYPE}.config /kernel.config
COPY files/kernel/module-signing/module-signing-key.sh files/kernel/module-signing/ci-signing-key.pem /out/
RUN if grep -q '^CONFIG_MODULE_SIG=y' /kernel.config; then \
        printf '%s\n' "${MODULE_SIGNING_CERT_FPR}" > /out/fingerprint; \
    else \
        echo unsigned > /out/fingerprint; \
    fi

FROM kernel-base AS kernel-cloud
WORKDIR /sources/kernel
COPY --from=kernel-configs /cloud.config .config

FROM kernel-base AS kernel-default
WORKDIR /sources/kernel
COPY --from=kernel-configs /default.config .config

FROM kernel-${KERNEL_TYPE} AS kernel-build
# The kernel build uses every CPU of the machine it runs on, `nproc`, unless
# KERNEL_JOBS is given. It does not use JOBS: that is a build arg and part of the
# cache key, and the CI runners that build the kernel have more cores than the
# ones that read it from the cache, so a per-runner JOBS would split the cache.
# `nproc` is evaluated when the step runs and is not part of the key.
ARG KERNEL_JOBS
ARG MAX_LOAD
WORKDIR /sources/kernel
COPY --from=kernel-module-signing /out/ /sources/module-signing/
# This only builds the kernel
# Linux 7.0 added __attribute_const__ to include/uapi/linux/swab.h. That macro is defined in
# include/linux/compiler_types.h (kernel-internal), which host tools never include. Defining it
# empty silences the undefined-macro errors; it is only an optimization hint and has no effect
# on correctness for build-time host tools such as objtool and insn_sanity.
# The signing key is needed here for its certificate, which goes into the kernel's builtin
# keyring. `install` puts it where CONFIG_MODULE_SIG_KEY points and `remove` deletes it at the
# end of the step, so the private key is in no layer. A failed step leaves no layer either.
RUN --mount=type=secret,id=module-signing-key \
    hcflags='-D__attribute_const__=' && \
    sh /sources/module-signing/module-signing-key.sh install && \
    if [ ${ARCH} = "aarch64" ]; then \
    ARCH=arm64 make olddefconfig; \
    ARCH=arm64 make -s -j${KERNEL_JOBS:-$(nproc)} ${MAX_LOAD:+-l${MAX_LOAD}} HOSTCFLAGS="$hcflags" Image; \
    elif [ ${ARCH} = "riscv64" ]; then \
    ARCH=riscv make olddefconfig; \
    ARCH=riscv make -s -j${KERNEL_JOBS:-$(nproc)} ${MAX_LOAD:+-l${MAX_LOAD}} HOSTCFLAGS="$hcflags" Image; \
    else \
    ARCH=x86_64 make olddefconfig; \
    ARCH=x86_64 make -s -j${KERNEL_JOBS:-$(nproc)} ${MAX_LOAD:+-l${MAX_LOAD}} HOSTCFLAGS="$hcflags" bzImage; \
    fi && \
    sh /sources/module-signing/module-signing-key.sh remove
RUN if [ ${ARCH} = "aarch64" ]; then \
    export ARCH=arm64; \
    elif [ ${ARCH} = "riscv64" ]; then \
    export ARCH=riscv; \
    else \
    export ARCH=x86_64;\
    fi;  make -s -j${KERNEL_JOBS:-$(nproc)} ${MAX_LOAD:+-l${MAX_LOAD}} kernelrelease > /kernel/kernel-release ; make -s -j${KERNEL_JOBS:-$(nproc)} ${MAX_LOAD:+-l${MAX_LOAD}} kernelversion > /kernel/kernel-version
RUN if [ ${ARCH} = "aarch64" ]; then \
    ARCH=arm64 kver=$(cat /kernel/kernel-release) && cp arch/$ARCH/boot/Image /kernel/vmlinuz-${kver}; \
    elif [ ${ARCH} = "riscv64" ]; then \
    ARCH=riscv kver=$(cat /kernel/kernel-release) && cp arch/$ARCH/boot/Image /kernel/vmlinuz-${kver}; \
    else \
    ARCH=x86_64 kver=$(cat /kernel/kernel-release) && cp arch/$ARCH/boot/bzImage /kernel/vmlinuz-${kver};\
    fi
# link vmlinuz to our kernel
RUN ln -sfv /kernel/vmlinuz-$(cat /kernel/kernel-release) /kernel/vmlinuz

# The modules are built here, in the same stage lineage as the kernel image, and both
# travel together from this point on. CONFIG_MODULE_SIG_ALL=y signs every module at
# modules_install, and the kernel only loads a module signed by a certificate in its builtin
# keyring. Until the key was fixed (kernel-module-signing above), CONFIG_MODULE_SIG_KEY was
# certs/signing_key.pem, the path kbuild fills with a fresh throwaway key on every kernel
# build, and the one linear chain kernel-build -> kernel-modules -> kernel was meant to keep
# vmlinuz and lib/modules from the same build. It did not: in pull requests 896 and 899 the
# image carried a vmlinuz from one build and modules from another, mixed from the cache
# sources of the job, and the trusted boot rejected every module ("Loading of module with
# unavailable key is rejected"; with CONFIG_CRYPTO_FIPS=y a fips=1 boot panics on the first
# modular crypto algorithm it loads). With the same key in every build, a mix is harmless.
# The key is installed for these steps too, as in kernel-build: `make modules` may visit
# certs/, and modules_install signs with it.
FROM kernel-build AS kernel-modules
ARG KERNEL_JOBS
# This builds the modules
RUN --mount=type=secret,id=module-signing-key \
    hcflags='-D__attribute_const__=' && \
    sh /sources/module-signing/module-signing-key.sh install && \
    if [ ${ARCH} = "aarch64" ]; then \
    export ARCH=arm64; \
    elif [ ${ARCH} = "riscv64" ]; then \
    export ARCH=riscv; \
    else \
    export ARCH=x86_64;\
    fi && make -s -j${KERNEL_JOBS:-$(nproc)} ${MAX_LOAD:+-l${MAX_LOAD}} HOSTCFLAGS="$hcflags" modules && \
    sh /sources/module-signing/module-signing-key.sh remove
RUN --mount=type=secret,id=module-signing-key \
    sh /sources/module-signing/module-signing-key.sh install && \
    if [ ${ARCH} = "aarch64" ]; then \
    export ARCH=arm64; \
    elif [ ${ARCH} = "riscv64" ]; then \
    export ARCH=riscv; \
    else \
    export ARCH=x86_64;\
    fi && ZSTD_CLEVEL=19 INSTALL_MOD_PATH="/modules" INSTALL_MOD_STRIP=1 make -s -j${KERNEL_JOBS:-$(nproc)} ${MAX_LOAD:+-l${MAX_LOAD}} modules_install && \
    sh /sources/module-signing/module-signing-key.sh remove

# What the rest of the build takes from the kernel is /kernel and /modules, a few
# hundred MB. kernel-modules, which holds them, is more than 20 GB of layers: the
# build tree, the tools and the toolchain. A stage that runs a command or copies from
# it needs all of them on the machine, so a job that only wants the kernel would
# download them all. These stages are scratch plus a copy of the two directories,
# and kernel is the one the image stages use.
FROM scratch AS kernel-no-fips
COPY --from=kernel-modules /kernel /kernel
COPY --from=kernel-modules /modules /modules

# This will generate the needed FIPS HMAC for the kernel so dracut can verify it.
# It runs on stage1 plus the kernel image, not on kernel-modules, for the reason above,
# and writes only the checkfile to /hmac. kernel-fips below adds it to the copies.
FROM stage1 AS kernel-fips-hmac
WORKDIR /sources/
COPY --from=kernel-modules /kernel /kernel
# Generate the FIPS integrity HMAC for the kernel. libkcapi/sha512hmac can only reach the
# kernel crypto API through AF_ALG, which Docker's default seccomp profile blocks at build
# time (socket(AF_ALG) -> EPERM). Instead compute the HMAC with the FIPS OpenSSL (the
# openssl-${FIPS} alias selects the FIPS build): HMAC-SHA512 with the well-known sha512hmac
# key produces a byte-identical digest that `kcapi-hasher -c` accepts at runtime, and it
# needs no kernel crypto API so it works under qemu emulation for every architecture.
COPY --from=openssl /openssl/ /
# Make sure the kernel image we are about to hash actually exists and is not empty.
RUN kver=$(cat /kernel/kernel-release) && \
    [ -s "/kernel/vmlinuz-${kver}" ] || { echo "ERROR: kernel image /kernel/vmlinuz-${kver} is missing or empty" >&2; exit 1; }
# Compute the HMAC and write the checkfile with the runtime /boot path so dracut can verify it at boot.
RUN kver=$(cat /kernel/kernel-release) && \
    hmac=$(openssl dgst -sha512 -hmac "FIPS-FTW-RHT2009" "/kernel/vmlinuz-${kver}" | awk '{print $NF}') && \
    [ -n "${hmac}" ] || { echo "ERROR: computed kernel HMAC is empty" >&2; exit 1; } && \
    mkdir -p /hmac && \
    printf '%s  /boot/vmlinuz-%s\n' "${hmac}" "${kver}" > "/hmac/.vmlinuz-${kver}.hmac"
# Make sure the checkfile was actually written, then set the permissions dracut expects.
RUN kver=$(cat /kernel/kernel-release) && \
    [ -s "/hmac/.vmlinuz-${kver}.hmac" ] || { echo "ERROR: generated /hmac/.vmlinuz-${kver}.hmac is empty" >&2; exit 1; } && \
    chmod 0644 "/hmac/.vmlinuz-${kver}.hmac"

FROM scratch AS kernel-fips
COPY --from=kernel-modules /kernel /kernel
COPY --from=kernel-modules /modules /modules
COPY --from=kernel-fips-hmac /hmac/ /kernel/

FROM kernel-${FIPS} AS kernel

FROM kernel-base AS kernel-headers
ARG KERNEL_JOBS
ARG MAX_LOAD
# headers_install copies the headers with rsync, which kernel-base does not have.
# rsync and the libraries it links (libacl, libattr, liblz4, libxxhash; libz and
# libzstd are already there) are added here only, so a change to any of them
# re-runs this quick step and leaves the kernel build alone.
COPY --from=xxhash /xxhash/ /
COPY --from=lz4 /lz4/ /
COPY --from=attr /attr/ /
COPY --from=acl /acl/ /
COPY --from=rsync /rsync/ /
WORKDIR /sources/kernel
# This installs the headers
RUN if [ ${ARCH} = "aarch64" ]; then \
    export ARCH=arm64; \
    elif [ ${ARCH} = "riscv64" ]; then \
    export ARCH=riscv; \
    else \
    export ARCH=x86_64;\
    fi; make -s -j${KERNEL_JOBS:-$(nproc)} ${MAX_LOAD:+-l${MAX_LOAD}} headers_install INSTALL_HDR_PATH=/linux-headers

# This copies some extra stuff from the kernel, like the kernel version and config, that we can use in the toolchain if needed
# This way we dont have to rebuild the kernel or the modules
# Module.symvers is useful to build out-of-tree modules against our kernel, it contains the
# exported symbols from the kernel that modules can use.
# Scratch plus copies, not a stage on top of kernel-modules, for the reason given at kernel-no-fips.
FROM scratch AS kernel-misc
COPY --from=kernel-modules /kernel/kernel-version /output/kernel-version
COPY --from=kernel-modules /kernel/kernel-release /output/kernel-release
COPY --from=kernel-modules /sources/kernel/.config /output/kernel-config
COPY --from=kernel-modules /sources/kernel/Module.symvers /output/Module.symvers

# Everything the rest of the build takes from the kernel stages, in one target: the
# kernel and modules as the image stages copy them (kernel, so the FIPS HMAC is part
# of it on a FIPS build), kernel-misc and the installed headers. The CI kernel jobs
# build this target, so their cache holds every one of those steps and the image jobs
# find them there instead of building the HMAC or the headers themselves. Nothing
# copies from this stage.
FROM scratch AS kernel-artifacts
COPY --from=kernel /kernel /kernel
COPY --from=kernel /modules /modules
COPY --from=kernel-misc /output /kernel-misc
COPY --from=kernel-headers /linux-headers /linux-headers

## kbd for setting the console keymap and font
FROM rsync AS kbd
ARG JOBS
ARG MAX_LOAD
COPY --from=pkgconfig /pkgconfig/ /

# Use coreutils for install as it needs ln to support relative symlinks
COPY --from=coreutils /coreutils /coreutils
RUN rsync -aHAX --keep-dirlinks  /coreutils/. /
# Use openssl for libssl and libcrypto
COPY --from=openssl /openssl/ /
COPY --from=libcap /libcap /libcap
RUN rsync -aHAX --keep-dirlinks  /libcap/. /

COPY --from=sources-downloader /sources/downloads/kbd.tar.gz /sources/
RUN mkdir -p /kbd
WORKDIR /sources
RUN tar -xf kbd.tar.gz && mv kbd-* kbd
WORKDIR /sources/kbd
RUN ./configure --quiet --prefix=/usr --disable-tests --disable-vlock -enable-libkeymap --enable-libkfont --disable-nls
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install DESTDIR=/kbd

## strace
FROM rsync AS strace
ARG JOBS
ARG MAX_LOAD
COPY --from=gawk /gawk/ /
COPY --from=sources-downloader /sources/downloads/strace.tar.xz /sources/
RUN mkdir -p /strace
WORKDIR /sources
RUN tar -xf strace.tar.xz && mv strace-* strace
WORKDIR /sources/strace
RUN ./configure ${COMMON_CONFIGURE_ARGS} --enable-mpers=check
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install DESTDIR=/strace

## ncurses — `less` refuses to configure without a terminal library and
## this image has never shipped one, so build the narrowest thing that
## satisfies it instead of a general-purpose ncurses:
##
##   --with-termlib=tinfo   split the terminfo lookups into libtinfo so
##                          less links that instead of all of curses
##   --with-shared
##   --without-normal       shared libtinfo only, no static archives
##                          (--disable-static from COMMON_CONFIGURE_ARGS
##                          is not an option ncurses knows)
##
## The utility programs stay enabled because `tic` compiles the terminfo
## database during `make install` — --without-progs leaves $TIC empty and
## the install dies on `run_tic.sh: -V: not found`. They are installed
## into a throwaway DESTDIR: only libtinfo, the headers and a handful of
## terminfo entries get promoted to /ncurses, so the image gains 27K of
## terminal descriptions instead of the full ~2700-entry database. The
## kept entries cover what a Kairos console reports: VGA console, serial,
## ssh from a graphical terminal, and the two multiplexers.
FROM rsync AS ncurses
ARG JOBS
ARG MAX_LOAD
COPY --from=sources-downloader /sources/downloads/ncurses.tar.gz /sources/
RUN mkdir -p /ncurses
WORKDIR /sources
RUN tar -xf ncurses.tar.gz && mv ncurses-* ncurses
WORKDIR /sources/ncurses
RUN ./configure ${COMMON_CONFIGURE_ARGS} \
        --with-shared \
        --without-normal \
        --with-termlib=tinfo \
        --without-ada \
        --without-cxx \
        --without-cxx-binding \
        --without-debug \
        --without-manpages \
        --without-tests
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install DESTDIR=/ncurses-full
RUN mkdir -p /ncurses/usr/include /ncurses/usr/lib && \
    cp -a /ncurses-full/usr/lib/libtinfo.so* /ncurses/usr/lib/ && \
    cp -a /ncurses-full/usr/include/*.h /ncurses/usr/include/ && \
    for term in ansi dumb linux screen screen-256color tmux tmux-256color \
                vt100 vt102 vt220 xterm xterm-color xterm-256color; do \
        dir=$(printf %.1s "${term}"); \
        install -Dm644 "/ncurses-full/usr/share/terminfo/${dir}/${term}" \
            "/ncurses/usr/share/terminfo/${dir}/${term}"; \
    done

## ncurses-runtime — the subset that ships in /skeleton: libtinfo and
## the terminfo entries, but not the headers, which are only needed at
## build time by the `less` stage (see COPY --from=ncurses / above).
FROM scratch AS ncurses-runtime
COPY --from=ncurses /ncurses/usr/lib/ /usr/lib/
COPY --from=ncurses /ncurses/usr/share/terminfo/ /usr/share/terminfo/

## less — real upstream `less`, replacing the busybox applet.
## The busybox `less` mishandles systemd's pagination and color codes
## (see kairos-io/kairos#3815); shipping the real thing lets us drop
## the SYSTEMD_COLORS=0 fallback in /etc/profile.d.
FROM rsync AS less
ARG JOBS
ARG MAX_LOAD
COPY --from=ncurses /ncurses/ /
COPY --from=sources-downloader /sources/downloads/less.tar.gz /sources/
RUN mkdir -p /less
WORKDIR /sources
RUN tar -xf less.tar.gz && mv less-* less
WORKDIR /sources/less
RUN ./configure ${COMMON_CONFIGURE_ARGS}
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install DESTDIR=/less && \
    rm -rf /less/usr/share/man

## wireless-regdb: the signed regulatory database cfg80211 loads at runtime.
## The kernel config sets CFG80211_REQUIRE_SIGNED_REGDB and
## CFG80211_USE_KERNEL_REGDB_KEYS, so the kernel accepts regulatory.db only
## with a regulatory.db.p7s signed by the wireless-regdb maintainer's key that
## it carries built in. Without both files cfg80211 logs "failed to load
## regulatory.db" and stays on the world domain (kairos-io/kairos#5529).
## The release tarball ships the two files prebuilt and signed, so this only
## copies them: no python, no db2fw, no CRDA regulatory.bin, no man pages.
FROM rsync AS wireless-regdb
COPY --from=sources-downloader /sources/downloads/wireless-regdb.tar.xz /sources/
WORKDIR /sources
RUN tar -xf wireless-regdb.tar.xz && mv wireless-regdb-* wireless-regdb && \
    install -D -m 0644 wireless-regdb/regulatory.db /wireless-regdb/usr/lib/firmware/regulatory.db && \
    install -D -m 0644 wireless-regdb/regulatory.db.p7s /wireless-regdb/usr/lib/firmware/regulatory.db.p7s

## libmnl
FROM rsync AS libmnl
ARG JOBS
ARG MAX_LOAD
COPY --from=sources-downloader /sources/downloads/libmnl.tar.bz2 /sources/
RUN mkdir -p /libmnl
WORKDIR /sources
RUN tar -xf libmnl.tar.bz2 && mv libmnl-* libmnl
WORKDIR /sources/libmnl
RUN ./configure ${COMMON_CONFIGURE_ARGS}
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install DESTDIR=/libmnl

## libnftnl
FROM rsync AS libnftnl
ARG JOBS
ARG MAX_LOAD
COPY --from=libmnl /libmnl/ /
COPY --from=pkgconfig /pkgconfig/ /
COPY --from=sources-downloader /sources/downloads/libnftnl.tar.xz /sources/
RUN mkdir -p /libnftnl
WORKDIR /sources
RUN tar -xf libnftnl.tar.xz && mv libnftnl-* libnftnl
WORKDIR /sources/libnftnl
RUN ./configure ${COMMON_CONFIGURE_ARGS}
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install DESTDIR=/libnftnl

## iptables
FROM rsync AS iptables
ARG JOBS
ARG MAX_LOAD
COPY --from=libmnl /libmnl/ /
COPY --from=libnftnl /libnftnl/ /
COPY --from=libcap /libcap /libcap
RUN rsync -aHAX --keep-dirlinks  /libcap/. /
COPY --from=pkgconfig /pkgconfig/ /
COPY --from=sources-downloader /sources/downloads/iptables.tar.xz /sources/
RUN mkdir -p /iptables
WORKDIR /sources
RUN tar -xf iptables.tar.xz && mv iptables-* iptables
WORKDIR /sources/iptables
# Remove the include of if_ether.h that is not available in our musl toolchain
# otherwise its redeclared in other headers and fails the build
RUN sed -i '/^[[:space:]]*#include[[:space:]]*<linux\/if_ether\.h>/d' extensions/*.c

RUN ./configure ${COMMON_CONFIGURE_ARGS} --with-xtlibdir=/usr/lib/xtables --enable-nftables  --disable-legacy-utils --disable-bpf-compiler --disable-nfs --disable-libipq
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install DESTDIR=/iptables

## nftables - the nft CLI and libnftables, built on the libmnl and libnftnl above.
## --with-mini-gmp uses the bundled big-number code, so there is no gmp dependency.
## --without-cli drops the interactive prompt, which needs readline or editline.
## nftables.service is upstream's. It only runs when /etc/nftables/rules/main.nft
## exists, and the image presets it disabled (files/systemd/80-hadron-base-tools.preset).
FROM rsync AS nftables
ARG JOBS
ARG MAX_LOAD
COPY --from=libmnl /libmnl/ /
COPY --from=libnftnl /libnftnl/ /
COPY --from=pkgconfig /pkgconfig/ /
COPY --from=sources-downloader /sources/downloads/nftables.tar.xz /sources/
RUN mkdir -p /nftables
WORKDIR /sources
RUN tar -xf nftables.tar.xz && mv nftables-* nftables
WORKDIR /sources/nftables
RUN ./configure ${COMMON_CONFIGURE_ARGS} --sysconfdir=/etc --with-mini-gmp --without-cli --without-json --without-xtables --disable-python --disable-man-doc --with-unitdir=/usr/lib/systemd/system
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install DESTDIR=/nftables

## wireguard-tools - wg and wg-quick (a bash script) plus the wg-quick@ unit.
## The kernel side (CONFIG_WIREGUARD) is already in the kernel config.
FROM rsync AS wireguard-tools
ARG JOBS
ARG MAX_LOAD
COPY --from=sources-downloader /sources/downloads/wireguard-tools.tar.xz /sources/
RUN mkdir -p /wireguard-tools
WORKDIR /sources
RUN tar -xf wireguard-tools.tar.xz && mv wireguard-tools-* wireguard-tools
WORKDIR /sources/wireguard-tools/src
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}}
RUN make -s install DESTDIR=/wireguard-tools PREFIX=/usr WITH_WGQUICK=yes WITH_SYSTEMDUNITS=yes WITH_BASHCOMPLETION=no

## talloc - only needed by mount.cifs from cifs-utils. Built with waf, so it
## needs the python-build stage. No python bindings.
FROM python-build AS talloc
ARG JOBS
ARG MAX_LOAD
COPY --from=sources-downloader /sources/downloads/talloc.tar.gz /sources/
WORKDIR /sources
RUN tar -xf talloc.tar.gz && mv talloc-* talloc
WORKDIR /sources/talloc
RUN ./configure --prefix=/usr --disable-python --disable-rpath --disable-rpath-install --bundled-libraries=NONE --builtin-libraries=replace
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}}
RUN make -s install DESTDIR=/talloc

## cifs-utils - only mount.cifs (and its mount.smb3 link). The Kerberos, keyring,
## ACL, idmap and PAM helpers are off, so there is no krb5 or PAM dependency.
## libcap is off too: mount.cifs only uses it to drop privileges when it is setuid,
## and the image ships it as a plain root-only helper.
## ROOTSBINDIR puts the helper in /usr/sbin, which /sbin links to.
FROM rsync AS cifs-utils
ARG JOBS
ARG MAX_LOAD
COPY --from=talloc /talloc/ /
COPY --from=pkgconfig /pkgconfig/ /
COPY --from=sources-downloader /sources/downloads/cifs-utils.tar.bz2 /sources/
RUN mkdir -p /cifs-utils
WORKDIR /sources
RUN tar -xf cifs-utils.tar.bz2 && mv cifs-utils-* cifs-utils
WORKDIR /sources/cifs-utils
RUN ./configure --quiet --prefix=/usr --host=${TARGET} --build=${TARGET} --disable-cifsupcall --disable-cifscreds --disable-cifsidmap --disable-cifsacl --disable-smbinfo --disable-pythontools --disable-pam --disable-systemd --disable-man --without-libcap --with-libcap-ng=no ROOTSBINDIR=/usr/sbin
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}}
RUN make -s install DESTDIR=/cifs-utils ROOTSBINDIR=/usr/sbin
# mount.cifs links libtalloc.so.2, so ship the library next to it.
COPY --from=talloc /talloc /talloc
RUN mkdir -p /cifs-utils/usr/lib && cp -a /talloc/usr/lib/libtalloc.so* /cifs-utils/usr/lib/

## iproute2 - the full ip, ss, bridge and tc. The BusyBox ip applet cannot parse
## `ip rule add not fwmark ...`, which wg-quick uses for a full tunnel. Installed
## into /usr/sbin, the same path as the applet link, so the file replaces the link
## when the image is merged (/sbin and /bin link into /usr). Built on libmnl.
## Only the tools Hadron needs are built: the rest (devlink, rdma, tipc, vdpa,
## dcb, genl) pull in more headers and are not needed.
FROM rsync AS iproute2
ARG JOBS
ARG MAX_LOAD
COPY --from=libmnl /libmnl/ /
# tc builds its ematch parser with flex and bison, and both run m4.
COPY --from=m4 /m4/ /
COPY --from=flex /flex/ /
COPY --from=bison /bison/ /
COPY --from=pkgconfig /pkgconfig/ /
COPY --from=sources-downloader /sources/downloads/iproute2.tar.xz /sources/
RUN mkdir -p /iproute2
WORKDIR /sources
RUN tar -xf iproute2.tar.xz && mv iproute2-* iproute2
WORKDIR /sources/iproute2
RUN ./configure --libbpf_force off
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} SUBDIRS="lib ip tc bridge misc netem" SBINDIR=/usr/sbin
RUN make -s install DESTDIR=/iproute2 SUBDIRS="lib ip tc bridge misc netem" SBINDIR=/usr/sbin PREFIX=/usr

## libnfnetlink (low-level netlink helper used by the libnetfilter_* libs)
FROM rsync AS libnfnetlink
ARG JOBS
ARG MAX_LOAD
COPY --from=pkgconfig /pkgconfig/ /
COPY --from=sources-downloader /sources/downloads/libnfnetlink.tar.bz2 /sources/
RUN mkdir -p /libnfnetlink
WORKDIR /sources
RUN tar -xf libnfnetlink.tar.bz2 && mv libnfnetlink-* libnfnetlink
WORKDIR /sources/libnfnetlink
RUN ./configure ${COMMON_CONFIGURE_ARGS}
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install DESTDIR=/libnfnetlink

## libnetfilter_conntrack (conntrack object/netlink library used by conntrack-tools)
FROM rsync AS libnetfilter_conntrack
ARG JOBS
ARG MAX_LOAD
COPY --from=libmnl /libmnl/ /
COPY --from=libnfnetlink /libnfnetlink/ /
COPY --from=pkgconfig /pkgconfig/ /
COPY --from=sources-downloader /sources/downloads/libnetfilter_conntrack.tar.xz /sources/
RUN mkdir -p /libnetfilter_conntrack
WORKDIR /sources
RUN tar -xf libnetfilter_conntrack.tar.xz && mv libnetfilter_conntrack-* libnetfilter_conntrack
WORKDIR /sources/libnetfilter_conntrack
RUN ./configure ${COMMON_CONFIGURE_ARGS}
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install DESTDIR=/libnetfilter_conntrack

## libnetfilter_cttimeout (connection-tracking timeout policy library used by conntrackd)
FROM rsync AS libnetfilter_cttimeout
ARG JOBS
ARG MAX_LOAD
COPY --from=libmnl /libmnl/ /
COPY --from=pkgconfig /pkgconfig/ /
COPY --from=sources-downloader /sources/downloads/libnetfilter_cttimeout.tar.bz2 /sources/
RUN mkdir -p /libnetfilter_cttimeout
WORKDIR /sources
RUN tar -xf libnetfilter_cttimeout.tar.bz2 && mv libnetfilter_cttimeout-* libnetfilter_cttimeout
WORKDIR /sources/libnetfilter_cttimeout
RUN ./configure ${COMMON_CONFIGURE_ARGS}
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install DESTDIR=/libnetfilter_cttimeout

## libnetfilter_cthelper (user-space conntrack helper library used by conntrackd)
FROM rsync AS libnetfilter_cthelper
ARG JOBS
ARG MAX_LOAD
COPY --from=libmnl /libmnl/ /
COPY --from=pkgconfig /pkgconfig/ /
COPY --from=sources-downloader /sources/downloads/libnetfilter_cthelper.tar.bz2 /sources/
RUN mkdir -p /libnetfilter_cthelper
WORKDIR /sources
RUN tar -xf libnetfilter_cthelper.tar.bz2 && mv libnetfilter_cthelper-* libnetfilter_cthelper
WORKDIR /sources/libnetfilter_cthelper
RUN ./configure ${COMMON_CONFIGURE_ARGS}
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install DESTDIR=/libnetfilter_cthelper

## libnetfilter_queue (packet-queueing library used by conntrack-tools)
FROM rsync AS libnetfilter_queue
ARG JOBS
ARG MAX_LOAD
COPY --from=libmnl /libmnl/ /
COPY --from=libnfnetlink /libnfnetlink/ /
COPY --from=pkgconfig /pkgconfig/ /
COPY --from=sources-downloader /sources/downloads/libnetfilter_queue.tar.bz2 /sources/
RUN mkdir -p /libnetfilter_queue
WORKDIR /sources
RUN tar -xf libnetfilter_queue.tar.bz2 && mv libnetfilter_queue-* libnetfilter_queue
WORKDIR /sources/libnetfilter_queue
RUN ./configure ${COMMON_CONFIGURE_ARGS}
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install DESTDIR=/libnetfilter_queue

## libaio for lvm2
FROM rsync AS libaio
# remove -lto from CFLAGS as it causes issues building libaio
ENV CFLAGS="${CFLAGS//-flto=auto/}"
ARG JOBS
ARG MAX_LOAD
COPY --from=bash /bash /bash
RUN rsync -aHAX --keep-dirlinks  /bash/. /
COPY --from=sources-downloader /sources/downloads/libaio.tar.gz /sources/
RUN mkdir -p /libaio
WORKDIR /sources
RUN tar -xf libaio.tar.gz && mv libaio-* libaio
WORKDIR /sources/libaio
# Avoid building the static libaio.a as we only need the shared one
RUN sed -i '/install.*libaio.a/s/^/#/' src/Makefile
RUN make -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}}
RUN DESTDIR=/libaio make -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install

## lvm2 for dmsetup, devmapper and so on
## TODO: build it with systemd support
FROM rsync AS lvm2
ARG JOBS
ARG MAX_LOAD
COPY --from=pkgconfig /pkgconfig/ /
COPY --from=libaio /libaio/ /
COPY --from=readline /readline/ /
COPY --from=sources-downloader /sources/downloads/lvm2.tgz /sources/
COPY --from=sources-downloader /sources/downloads/aports.tar.gz /sources/patches/

RUN mkdir -p /lvm2

# extract the aport patch to apply to lvm2
WORKDIR /sources/patches
RUN tar -xf aports.tar.gz && mv aports-* aport
WORKDIR /sources
RUN tar -xf lvm2.tgz && mv LVM2* lvm2
WORKDIR /sources/lvm2
# patch it
RUN patch -p1 < /sources/patches/aport/main/lvm2/fix-stdio-usage.patch
# Note: lvm2 ignores opt flags like -Os so we have to set it directly during configure
# This is the diff between a 4Mb lvm2 vs a 600Kb!!
RUN ./configure --prefix=/usr --libdir=/usr/lib --enable-pkgconfig --with-optimisation=-Os
# Build parallel, install serial. lvm2's install_device-mapper target
# installs dmsetup and then creates dmstats/dmsetup.static as symlinks in
# separate sub-rules that race on the same destination path under -j > 1:
#   [INSTALL] dmsetup
#   [INSTALL] dmsetup
#   ln: /lvm2/usr/sbin/dmstats: File exists
# `-j1` on install only costs a second or two.
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && make -s -j1 install_device-mapper DESTDIR=/lvm2

FROM rsync AS jsonc
ARG JOBS
ARG MAX_LOAD
COPY --from=cmake /cmake/ /
COPY --from=bash /bash /bash
RUN rsync -aHAX --keep-dirlinks  /bash/. /
COPY --from=readline /readline/ /
COPY --from=openssl /openssl/ /
COPY --from=sources-downloader /sources/downloads/json-c.tar.gz /sources/

RUN mkdir -p /jsonc
WORKDIR /sources
RUN tar -xf json-c.tar.gz && mv json-c-* jsonc
WORKDIR /sources/jsonc-build/
RUN cmake ../jsonc -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_POLICY_VERSION_MINIMUM=3.5 -DCMAKE_BUILD_TYPE=MinSizeRel -DCMAKE_BUILD_TYPE=release -DBUILD_STATIC_LIBS=OFF -DCMAKE_C_FLAGS="${CFLAGS}" -DCMAKE_EXE_LINKER_FLAGS="${LDFLAGS}" -DCMAKE_INSTALL_LIBDIR=lib
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install DESTDIR=/jsonc && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install

# pax-utils provives scanelf which lddconfig needs
FROM python-build AS pax-utils
ARG JOBS
ARG MAX_LOAD
COPY --from=sources-downloader /sources/downloads/pax-utils.tar.gz /sources/
RUN mkdir -p /pax-utils
WORKDIR /sources
RUN tar -xf pax-utils.tar.gz && mv pax-utils-* pax-utils
WORKDIR /sources/pax-utils
RUN pip3 install meson ninja
RUN meson setup buildDir ${COMMON_MESON_FLAGS} -Dtests=false -Duse_fuzzing=false
RUN DESTDIR=/pax-utils ninja -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} -C buildDir install
RUN ninja -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} -C buildDir install

# Build URCU static as its only used by multipathd and never reused again, we can save space this way
FROM rsync AS urcu
ARG JOBS
ARG MAX_LOAD
ENV CFLAGS="${CFLAGS} -fPIC"
COPY --from=pkgconfig /pkgconfig/ /
COPY --from=libcap /libcap /libcap
RUN rsync -aHAX --keep-dirlinks  /libcap/. /
COPY --from=pax-utils /pax-utils/ /

COPY --from=sources-downloader /sources/downloads/urcu.tar.bz2 /sources/
WORKDIR /sources
RUN mkdir -p /urcu
RUN tar -xf urcu.tar.bz2 && mv userspace-rcu-* urcu
WORKDIR /sources/urcu
RUN ./configure --quiet --prefix=/usr --host=${TARGET} --build=${BUILD} --enable-lto --disable-shared --enable-static --sysconfdir=/etc --mandir=/usr/share/man --infodir=/usr/share/info --localstatedir=/var
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install DESTDIR=/urcu && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install

## e2fsprogs for mkfs.ext4, e2fsck, tune2fs, etc
FROM rsync AS e2fsprogs
ARG JOBS
ARG MAX_LOAD
COPY --from=pkgconfig /pkgconfig/ /
COPY --from=util-linux /util-linux /util-linux
RUN rsync -aHAX --keep-dirlinks  /util-linux/. /

COPY --from=sources-downloader /sources/downloads/e2fsprogs.tar.xz /sources/
RUN mkdir -p /e2fsprogs
WORKDIR /sources
RUN tar -xf e2fsprogs.tar.xz && mv e2fsprogs-* e2fsprogs
WORKDIR /sources/e2fsprogs
RUN ./configure ${COMMON_CONFIGURE_ARGS} --disable-uuidd --disable-libuuid --disable-libblkid --disable-nls --enable-elf-shlibs  --disable-fsck --enable-symlink-install --disable-more
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install DESTDIR=/e2fsprogs && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install

## Provides mkfs.fat and fsck.fat
FROM rsync AS dosfstools
ARG JOBS
ARG MAX_LOAD
COPY --from=sources-downloader /sources/downloads/dosfstools.tar.gz /sources/
RUN mkdir -p /dosfstools
WORKDIR /sources
RUN tar -xf dosfstools.tar.gz && mv dosfstools-* dosfstools
WORKDIR /sources/dosfstools
# --enable-compat-symlinks adds mkfs.vfat and fsck.vfat; kairos-agent
# formats the EFI system partition with mkfs.vfat.
RUN ./configure ${COMMON_CONFIGURE_ARGS} --enable-compat-symlinks
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install DESTDIR=/dosfstools

FROM rsync AS libxml
ARG JOBS
ARG MAX_LOAD
RUN mkdir -p /libxml
COPY --from=pkgconfig /pkgconfig/ /

COPY --from=sources-downloader /sources/downloads/libxml2.tar.xz /sources/
WORKDIR /sources
RUN tar -xf libxml2.tar.xz && mv libxml2-* libxml2
WORKDIR /sources/libxml2
RUN ./configure ${COMMON_CONFIGURE_ARGS} --without-python
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install DESTDIR=/libxml

## bsd-compat-headers - <sys/queue.h>, <sys/cdefs.h>, <sys/tree.h>. musl does
## not ship these BSD compatibility headers; Alpine packages them as the
## `bsd-compat-headers` aport. Several packages we build (libtirpc, nfs-utils)
## need them at compile time, so we factor the extraction into a single small
## stage and COPY --from in each consumer.
FROM alpine-base AS bsd-compat-headers
COPY --from=sources-downloader /sources/downloads/aports.tar.gz /sources/
WORKDIR /sources
RUN tar -xf aports.tar.gz && mv aports-* aport
RUN install -Dm644 -t /bsd-compat-headers/usr/include/sys \
      aport/main/bsd-compat-headers/cdefs.h \
      aport/main/bsd-compat-headers/queue.h \
      aport/main/bsd-compat-headers/tree.h

## libtirpc - userspace SunRPC library. Required by nfs-utils since glibc/musl
## do not ship sunrpc. --disable-gssapi avoids the krb5 dependency.
##
## libtirpc uses <sys/queue.h> and <sys/cdefs.h>; see the bsd-compat-headers
## stage above for the source of those.
FROM rsync AS libtirpc
ARG JOBS
ARG MAX_LOAD
COPY --from=pkgconfig /pkgconfig/ /
COPY --from=bsd-compat-headers /bsd-compat-headers/ /

COPY --from=sources-downloader /sources/downloads/libtirpc.tar.bz2 /sources/
RUN mkdir -p /libtirpc
WORKDIR /sources
RUN tar -xf libtirpc.tar.bz2 && mv libtirpc-* libtirpc
WORKDIR /sources/libtirpc
## --enable-rpcdb forces libtirpc to ship the BSD RPC database functions
## (getrpcent/getrpcbyname/getrpcbynumber/setrpcent/endrpcent). They are
## OFF by default because glibc ships them in libc, but musl does not and
## nfs-utils' configure requires them. Without this flag, nfs-utils fails:
##   configure: error: Neither getrpcbynumber_r nor getrpcbynumber are available
RUN ./configure ${COMMON_CONFIGURE_ARGS} \
      --sysconfdir=/etc \
      --disable-gssapi \
      --disable-authdes \
      --enable-rpcdb
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}}
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install DESTDIR=/libtirpc

## conntrack-tools (conntrack + conntrackd binaries). Defined after libtirpc
## because conntrackd's RPC sync support requires it at configure time.
FROM rsync AS conntrack-tools
ARG JOBS
ARG MAX_LOAD
COPY --from=libmnl /libmnl/ /
COPY --from=libnfnetlink /libnfnetlink/ /
COPY --from=libnetfilter_conntrack /libnetfilter_conntrack/ /
COPY --from=libnetfilter_cttimeout /libnetfilter_cttimeout/ /
COPY --from=libnetfilter_cthelper /libnetfilter_cthelper/ /
COPY --from=libnetfilter_queue /libnetfilter_queue/ /
COPY --from=flex /flex/ /
COPY --from=bison /bison/ /
COPY --from=libtirpc /libtirpc/ /
COPY --from=pkgconfig /pkgconfig/ /
COPY --from=sources-downloader /sources/downloads/conntrack-tools.tar.xz /sources/
RUN mkdir -p /conntrack-tools
WORKDIR /sources
RUN tar -xf conntrack-tools.tar.xz && mv conntrack-tools-* conntrack-tools
WORKDIR /sources/conntrack-tools
RUN ./configure ${COMMON_CONFIGURE_ARGS}
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install DESTDIR=/conntrack-tools

## procps-ng — provides the sysctl(8) CLI. systemd-sysctl only applies
## drop-in config files (it cannot read/list/set keys at runtime) and is
## explicitly not a sysctl replacement upstream. Consumers like Stylus run
## `sysctl --system` in preflight, so we ship the real binary. Final image
## only (baremetal), not the container base. Built with a static libproc2
## (--disable-shared --enable-static) so the result is a single
## self-contained binary; ncurses/nls/kill/pidof are dropped since we only
## keep sysctl.
FROM rsync AS procps-ng
ARG JOBS
ARG MAX_LOAD
COPY --from=pkgconfig /pkgconfig/ /
COPY --from=sources-downloader /sources/downloads/procps-ng.tar.xz /sources/
WORKDIR /sources
RUN tar -xf procps-ng.tar.xz && mv procps-ng-* procps-ng
WORKDIR /sources/procps-ng
RUN ./configure ${COMMON_CONFIGURE_ARGS} \
      --disable-shared --enable-static \
      --disable-nls \
      --without-ncurses \
      --without-systemd \
      --disable-kill \
      --disable-pidof
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}}
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install DESTDIR=/procps-ng-full
## Keep only the sysctl binary (location varies by usrmerge layout)
RUN mkdir -p /procps-ng/usr/sbin && \
    cp "$(find /procps-ng-full -type f -name sysctl | head -n1)" /procps-ng/usr/sbin/sysctl


## libnl - netlink library. Hard build-time dep of nfs-utils >= 2.7 (used
## for the in-kernel notification netlink interface). Standard autotools
## build; --disable-cli drops the libnl CLI utilities we don't ship.
FROM rsync AS libnl
ARG JOBS
ARG MAX_LOAD
COPY --from=pkgconfig /pkgconfig/ /
COPY --from=flex /flex/ /
COPY --from=m4 /m4/ /
COPY --from=bison /bison/ /

COPY --from=sources-downloader /sources/downloads/libnl.tar.gz /sources/
RUN mkdir -p /libnl
WORKDIR /sources
RUN tar -xf libnl.tar.gz && mv libnl-* libnl
WORKDIR /sources/libnl
RUN ./configure ${COMMON_CONFIGURE_ARGS} \
      --sysconfdir=/etc \
      --disable-cli
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} \
 && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install DESTDIR=/libnl

## libevent - async event notification library. Hard build-time dep of
## nfs-utils (used by sm-notify and by the new netlink-based daemons).
FROM rsync AS libevent
ARG JOBS
ARG MAX_LOAD
COPY --from=pkgconfig /pkgconfig/ /
COPY --from=openssl /openssl/ /

COPY --from=sources-downloader /sources/downloads/libevent.tar.gz /sources/
RUN mkdir -p /libevent
WORKDIR /sources
RUN tar -xf libevent.tar.gz && mv libevent-* libevent
WORKDIR /sources/libevent
RUN ./configure ${COMMON_CONFIGURE_ARGS} \
      --sysconfdir=/etc \
      --disable-samples \
      --disable-libevent-regress
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} \
 && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install DESTDIR=/libevent

## keyutils - kernel keyring API + libkeyutils.so. Required by nfs-utils'
## nfsidmap binary, which the kernel calls via request-key for NFSv4 ID
## mapping. Plain Makefile build, not autotools — the cross-compile vars
## (CC, AR, LD) are picked up from ENV automatically; only LIBDIR is set
## here so the later nfs-utils build finds libkeyutils via pkg-config.
FROM rsync AS keyutils
ARG JOBS
ARG MAX_LOAD
COPY --from=sources-downloader /sources/downloads/keyutils.tar.gz /sources/
RUN mkdir -p /keyutils
WORKDIR /sources
RUN tar -xf keyutils.tar.gz && mv keyutils-* keyutils
WORKDIR /sources/keyutils
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install DESTDIR=/keyutils LIBDIR=/usr/lib

## nfs-utils - provides mount.nfs / mount.nfs4 host helpers required by
## `mount -t nfs`. Without them, Longhorn RWX (and any other in-cluster NFS
## storage) fails even though kernel NFS client modules are present.
## See https://github.com/kairos-io/kairos/issues/4086.
##
## Minimal client build:
##   --disable-gss          : no Kerberos / RPCSEC_GSS support (drops the krb5
##                            link dep; libevent is still pulled in by other
##                            code paths like rpc.idmapd)
##   --disable-nfsv4server  : kernel server is not in scope here
##   --disable-nfsdcld /
##   --disable-nfsdcltrack  : server-side state DB, not needed for client
##   --disable-nfsdctl      : kernel-server admin tool; pulls in readline
##                            which on this image links to libtermcap symbols
##                            that aren't shipped (no ncurses).
##   --disable-junction     : drops nfsref (NFS junction admin tool, server-side)
##   --without-tcp-wrappers : tcp_wrappers is dead, not shipped
##   --enable-tirpc         : use libtirpc (built above) instead of glibc sunrpc
##   --with-rpcgen=internal : build nfs-utils' bundled rpcgen instead of
##                            requiring a host one (Alpine builder has none).
FROM rsync AS nfs-utils
ARG JOBS
ARG MAX_LOAD
COPY --from=pkgconfig /pkgconfig/ /
COPY --from=libtirpc /libtirpc/ /
COPY --from=libnl /libnl/ /
COPY --from=libcap /libcap /libcap
RUN rsync -aHAX --keep-dirlinks /libcap/. /
COPY --from=util-linux /util-linux /util-linux
RUN rsync -aHAX --keep-dirlinks /util-linux/. /
COPY --from=sqlite3 /sqlite3/ /
COPY --from=libxml /libxml/ /
COPY --from=libevent /libevent/ /
COPY --from=keyutils /keyutils /keyutils
RUN rsync -aHAX --keep-dirlinks  /keyutils/. /

## BSD compat headers (queue.h, cdefs.h, tree.h) - musl does not ship these
## and nfs-utils uses them in several places.
COPY --from=bsd-compat-headers /bsd-compat-headers/ /

COPY --from=sources-downloader /sources/downloads/nfs-utils.tar.xz /sources/
RUN mkdir -p /nfs-utils
WORKDIR /sources
RUN tar -xf nfs-utils.tar.xz && mv nfs-utils-* nfs-utils
WORKDIR /sources/nfs-utils
# LIBS="-ltirpc": musl does not ship the BSD RPC database functions
# (getrpcbynumber*, getrpcbyname*); libtirpc provides them. nfs-utils' own
# AC_CHECK_FUNCS doesn't add libtirpc to the link line for the check, so
# we add it here. Without this configure fails with
# "Neither getrpcbynumber_r nor getrpcbynumber are available".
RUN LIBS="-ltirpc" \
    ./configure ${COMMON_CONFIGURE_ARGS} \
      --sysconfdir=/etc \
      --sbindir=/sbin \
      --enable-tirpc \
      --disable-gss \
      --disable-nfsv4server \
      --disable-nfsdcld \
      --disable-nfsdcltrack \
      --disable-nfsdctl \
      --disable-junction \
      --without-tcp-wrappers \
      --with-statedir=/var/lib/nfs \
      --with-rpcgen=internal

# musl >= 1.2 dropped stat64 / struct stat64 — `stat` is already 64-bit on
# all musl platforms. nfs-utils' bundled rpcgen still references the old
# names. Substitute them in-place; the fields are identical so this is a
# pure rename, no semantic change.
RUN sed -i 's/\bstruct stat64\b/struct stat/g; s/\bstat64 (/stat (/g; s/\bstat64(/stat(/g' \
      tools/rpcgen/rpc_main.c

# nfs-utils 2.9.2 bug: configure.ac AC_DEFINEs HAVE_NFSD_NETLINK
# unconditionally (line 259, outside AC_CHECK_HEADERS' action-if-found),
# so support/include/nfsdnl.h always emits the real declaration for
# nfsd_nl_cmd_str. But the implementation in support/nfs/nfsdnl.c is
# gated behind `if CONFIG_NFSDCTL` in support/nfs/Makefile.am, so with
# --disable-nfsdctl the symbol is declared, referenced by exportfs.c,
# and never defined - the link fails with:
#   undefined reference to `nfsd_nl_cmd_str'
# Force the inline stub branch of the header. Everything using it (only
# exportfs.c does, one call site) gets the "return -ENOSYS" stub, which
# is fine since we throw exportfs away in the trim step below.
RUN sed -i 's|^#ifdef HAVE_NFSD_NETLINK$|#if 0 /* patched: force stub, see Dockerfile */|' \
      support/include/nfsdnl.h

# nfs-utils 2.9.2 bug: support/nfs/getport.c uses offsetof() but is missing
# <stddef.h>. GCC 15 errors on the implicit declaration with
# -Werror=implicit-function-declaration (enabled by nfs-utils' own configure).
# Not musl-specific; regressed in 2.9.2. Not yet fixed upstream.
# Drop this whole block once we bump to a release that contains the fix.
# The grep guard makes it a no-op if the file already has the include;
# the sed anchors on <errno.h> rather than a line number so it survives reorders.
RUN if ! grep -q '^#include <stddef\.h>' support/nfs/getport.c; then \
        sed -i '/^#include <errno\.h>/a #include <stddef.h>' support/nfs/getport.c; \
    fi

RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} \
 && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install DESTDIR=/nfs-utils

# Trim to client-only. nfs-utils ships several server-side and NFSv3-only
# binaries that aren't useful on a Hadron node and only drag libnl,
# libxml2, and libevent into the final image. We already disable
# everything we can at configure-time (see flags above); the binaries
# listed here are built unconditionally — utils/Makefile.am hardcodes
# them as SUBDIRS with no AM_CONDITIONAL, so `rm -f` after install is
# the cleanest way to drop them.
#
# Kept:  mount.nfs[4], umount.nfs[4]  (the actual bug fix)
#        nfsidmap + libnfsidmap       (NFSv4 ID mapping via kernel keyring)
#        showmount, nfsstat, nfsiostat, mountstats, nfsconf  (client diag)
#        rpcdebug                                            (kernel debug toggle)
# Dropped: rpc.mountd, rpc.nfsd, exportfs, fsidd, nfsdclnts  (server)
#          rpc.statd, sm-notify, start-statd                 (NFSv3 NSM)
#          rpc.idmapd                                        (superseded by nfsidmap)
#          rpcctl, rpcgen                                    (server/build-only)
RUN rm -f \
      /nfs-utils/sbin/rpc.mountd \
      /nfs-utils/sbin/rpc.nfsd \
      /nfs-utils/sbin/exportfs \
      /nfs-utils/sbin/fsidd \
      /nfs-utils/sbin/nfsdclnts \
      /nfs-utils/sbin/rpc.statd \
      /nfs-utils/sbin/sm-notify \
      /nfs-utils/sbin/start-statd \
      /nfs-utils/sbin/rpc.idmapd \
      /nfs-utils/sbin/rpcctl

FROM rsync AS audit
ARG JOBS
ARG MAX_LOAD
COPY --from=autoconf /autoconf/ /
COPY --from=automake /automake/ /
COPY --from=libtool /libtool/ /
COPY --from=m4 /m4/ /
COPY --from=perl /perl/ /
COPY --from=pkgconfig /pkgconfig/ /
COPY --from=sources-downloader /sources/downloads/audit.tar.gz /sources/
RUN mkdir -p /audit
WORKDIR /sources
RUN tar -xf audit.tar.gz && mv audit-userspace-* audit
WORKDIR /sources/audit
RUN autoreconf -fi
RUN ./configure ${COMMON_CONFIGURE_ARGS} \
    --prefix=/usr \
    --sbindir=/sbin \
    --libdir=/usr/lib \
    --sysconfdir=/etc \
    --localstatedir=/var \
    --runstatedir=/run \
    --disable-dependency-tracking \
    --disable-zos-remote \
    --disable-listener \
    --disable-gssapi-krb5 \
    --disable-legacy-actions \
    --without-python3 \
    --without-golang \
    --without-libcap-ng \
    --without-io_uring \
    --without-apparmor \
    ## Keep 32-bit ARM table enabled: CIS Section 4 rules are shipped as
    ## arch=b64/arch=b32 pairs, and on aarch64 arch=b32 resolves to
    ## AUDIT_ARCH_ARM at userspace rule-parse time.
    --with-arm \
    --with-aarch64 \
    --with-riscv
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}}
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} DESTDIR=/audit install
RUN mkdir -p /audit/etc/audit/rules.d
RUN install -d -m 0700 /audit/var/log/audit
## Drop upstream example rule templates and audit aclocal macros.
RUN rm -rf /audit/usr/share/audit-rules \
 && rm -f /audit/usr/share/aclocal/*audit*.m4

## No need to have systemd support, systemd-cryptsetup picks cryptsetup directly
FROM rsync AS cryptsetup
ARG JOBS
ARG MAX_LOAD
COPY --from=pkgconfig /pkgconfig/ /
COPY --from=lvm2 /lvm2/ /
COPY --from=openssl /openssl/ /
COPY --from=coreutils /coreutils /coreutils
RUN rsync -aHAX --keep-dirlinks  /coreutils/. /
COPY --from=libcap /libcap /libcap
RUN rsync -aHAX --keep-dirlinks  /libcap/. /
COPY --from=util-linux /util-linux /util-linux
RUN rsync -aHAX --keep-dirlinks  /util-linux/. /
COPY --from=jsonc /jsonc/ /
COPY --from=bash /bash /bash
RUN rsync -aHAX --keep-dirlinks  /bash/. /
COPY --from=readline /readline/ /
COPY --from=pax-utils /pax-utils/ /
COPY --from=popt /popt/ /

COPY --from=sources-downloader /sources/downloads/cryptsetup.tar.xz /sources/
RUN mkdir -p /cryptsetup
WORKDIR /sources
RUN tar -xf cryptsetup.tar.xz && mv cryptsetup-* cryptsetup
WORKDIR /sources/cryptsetup
# You can build cryptsetup with fips extensions if you pass the --use-fips flag
# but that will only work when using gcrypt as the crypto backend
# Still, its not certified and building with the flag AND openssl will still give you a cryptsetupt hat reports as FIPS capable
# while its not, so we avoid confusion and just build without fips support at all here.
RUN ./configure ${COMMON_CONFIGURE_ARGS} --with-crypto-backend=openssl --disable-asciidoc  --disable-nls --disable-ssh-token
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install DESTDIR=/cryptsetup

FROM rsync AS parted
ARG JOBS
ARG MAX_LOAD
## device-mapper from lvm2
COPY --from=lvm2 /lvm2/ /

## util-linux for libuuid
COPY --from=util-linux /util-linux /util-linux
RUN rsync -aHAX --keep-dirlinks  /util-linux/. /


COPY --from=sources-downloader /sources/downloads/parted.tar.xz /sources/
RUN mkdir -p /parted
WORKDIR /sources
RUN tar -xf parted.tar.xz && mv parted-* parted
WORKDIR /sources/parted
RUN ./configure ${COMMON_CONFIGURE_ARGS} --without-readline
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install DESTDIR=/parted && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install

## freetype, build-time only: grub-mkfont links against it, and grub-mkfont is
## what turns the unifont glyphs into the .pf2 files the GRUB menu loads. The
## library is never copied into the final image, only into the grub-efi stage.
## Everything optional is off: grub-mkfont reads one BDF and writes a bitmap
## font, so zlib, png, brotli, bzip2 and harfbuzz would all be dead weight.
FROM rsync AS freetype
ARG JOBS
ARG MAX_LOAD
COPY --from=pkgconfig /pkgconfig/ /
COPY --from=sources-downloader /sources/downloads/freetype.tar.xz /sources/
RUN mkdir -p /freetype
WORKDIR /sources
RUN tar -xf freetype.tar.xz && mv freetype-* freetype
WORKDIR /sources/freetype
RUN ./configure ${COMMON_CONFIGURE_ARGS} \
    --with-zlib=no \
    --with-bzip2=no \
    --with-png=no \
    --with-harfbuzz=no \
    --with-brotli=no
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install DESTDIR=/freetype

## grub for bootloader installation
FROM python-build AS grub-base
COPY --from=pkgconfig /pkgconfig/ /
COPY --from=openssl /openssl/ /
COPY --from=bash /bash /bash
RUN rsync -aHAX --keep-dirlinks  /bash/. /
COPY --from=readline /readline/ /
COPY --from=util-linux /util-linux /util-linux
RUN rsync -aHAX --keep-dirlinks  /util-linux/. /
COPY --from=bison /bison/ /
COPY --from=flex /flex/ /
COPY --from=xz /xz/ /
COPY --from=m4 /m4/ /
COPY --from=lvm2 /lvm2/ /
COPY --from=gawk /gawk/ /

COPY --from=sources-downloader /sources/downloads/grub.tar.xz /sources/
WORKDIR /sources
RUN tar -xf grub.tar.xz && mv grub-* grub
WORKDIR /sources/grub
# flex 2.6.5 sizes scanner reads with BUFSIZ, which -nostdinc grub-core lacks
COPY --from=patch /patch/ /
COPY patches/0001-grub-flex-bufsiz-nostdinc.patch .
RUN patch -p1 < 0001-grub-flex-bufsiz-nostdinc.patch
#RUN echo depends bli part_gpt > grub-core/extra_deps.lst

FROM grub-base AS grub-efi
ARG JOBS
ARG MAX_LOAD
# Remove --gc-sections from CFLAGS
ARG CFLAGS="${CFLAGS//-Wl,--gc-sections/}"
ARG LDFLAGS="${LDFLAGS//-Wl,--gc-sections/}"
# Also remove flto
ARG CFLAGS="${CFLAGS//-flto=auto/}"
ARG LDFLAGS="${LDFLAGS//-flto=auto/}"
WORKDIR /sources/grub
RUN mkdir -p /grub-efi
# Fonts. Without these two inputs grub builds no .pf2 at all, `loadfont unicode`
# in the Kairos GRUB config finds nothing, gfxterm falls back to the plain text
# console and kairos-agent warns on every install. See kairos-io/kairos#5334.
#
# --with-unifont names the glyph source outright rather than leaving it to the
# well-known-directory scan in configure.ac, and --enable-grub-mkfont turns the
# freetype probe from a silent skip into a hard configure error. Both matter:
# the default for either one is "guess, and carry on quietly if the guess comes
# up empty", which is how a fontless image shipped in the first place.
#
# The BDF is unpacked here instead of handed over gzipped so that nothing
# depends on how freetype was configured for zlib.
COPY --from=freetype /freetype/ /
COPY --from=sources-downloader /sources/downloads/unifont.bdf.gz /sources/
RUN gzip -dc /sources/unifont.bdf.gz > /sources/grub/unifont.bdf
RUN ./configure ${COMMON_CONFIGURE_ARGS} --with-platform=efi --disable-efiemu --disable-werror \
    --enable-grub-mkfont --with-unifont=/sources/grub/unifont.bdf
# Reconfigure gnulib shipped with grub to avoid build issues
# This comes because on grub 2.14 these files are shipped pre-generated and they were built on a glibc system
# which causes issues when building on musl systems as it expects the bsd-compat-headers to be available
# which is not the case here. So we force regenerating these files with our musl toolchain so it can find there is no cdefs
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} -C grub-core/lib/gnulib
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install-strip DESTDIR=/grub-efi
# A missing FONT_SOURCE leaves the build green and silently drops the fonts,
# which is exactly how #5334 shipped unnoticed. Fail here instead. These are
# the three names kairos-agent copies onto the state partition
# (agent/pkg/constants GetGrubFonts).
RUN for f in ascii.pf2 euro.pf2 unicode.pf2; do \
		test -s "/grub-efi/usr/share/grub/$f" || \
			{ echo "grub built no $f: check FONT_SOURCE and --enable-grub-mkfont" >&2; exit 1; }; \
	done
# grub-mkfont is the only grub binary that links against freetype, and freetype
# stays in this stage, so shipping it would put a binary with an unresolvable
# NEEDED entry in the image. The fonts it produces are already built above;
# nothing on a running node calls it.
RUN rm -f /grub-efi/usr/bin/grub-mkfont
# The prefix should be empty so grub can find its config next to the efi file
RUN if [ "${ARCH}" = "aarch64" ]; then \
		grub_format="arm64-efi"; \
		grub_efi_name="grubaa64.efi"; \
	elif [ "${ARCH}" = "riscv64" ]; then \
		grub_format="riscv64-efi"; \
		grub_efi_name="grubriscv64.efi"; \
	else \
		grub_format="x86_64-efi"; \
		grub_efi_name="grubx64.efi"; \
	fi && \
	/grub-efi/usr/bin/grub-mkimage -O ${grub_format} \
		-d /grub-efi/usr/lib/grub/${grub_format} \
		--prefix= \
		-o /grub-efi/usr/lib/grub/${grub_format}/${grub_efi_name} \
		loopback cat squash4 xzio gzio serial regexp part_gpt ext2 fat normal \
        boot configfile part_msdos linux echo search search_label search_fs_uuid \
        search_fs_file chain loadenv gfxterm all_video iso9660 help test smbios \
        keystatus png gfxterm_background

FROM grub-base AS grub-bios
ARG JOBS
ARG MAX_LOAD
# Remove --gc-sections from CFLAGS
ARG CFLAGS="${CFLAGS//-Wl,--gc-sections/}"
ARG LDFLAGS="${LDFLAGS//-Wl,--gc-sections/}"
# Also remove flto
ARG CFLAGS="${CFLAGS//-flto=auto/}"
ARG LDFLAGS="${LDFLAGS//-flto=auto/}"
WORKDIR /sources/grub
RUN mkdir -p /grub-bios
# GRUB BIOS (i386-pc) is only supported on x86-64
RUN if [ "${ARCH}" = "x86-64" ]; then ./configure ${COMMON_CONFIGURE_ARGS} --with-platform=pc --disable-werror;fi
# Reconfigure gnulib shipped with grub to avoid build issues
# This comes because on grub 2.14 these files are shipped pre-generated and they were built on a glibc system
# which causes issues when building on musl systems as it expects the bsd-compat-headers to be available
# which is not the case here. So we force regenerating these files with our musl toolchain so it can find there is no cdefs
RUN if [ "${ARCH}" = "x86-64" ]; then make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} -C grub-core/lib/gnulib;fi
# GRUB 2.14 + binutils >= 2.4x regression (musl toolchain): force -Ttext instead of --image-base
#
# Symptom:
#   grub-install fails with:
#     ".../i386-pc/kernel.img is miscompiled: its start address is 0x9074 instead of 0x9000: ld.gold bug?."
#
# Root cause:
#   For the i386-pc target, GRUB requires kernel.img to have its entry point (and .text start) at 0x9000.
#   With newer binutils, GRUB's configure detects support for ld's --image-base and sets:
#       TARGET_IMG_BASE_LDOPT = -Wl,--image-base
#   Using --image-base sets the base address of the LOAD segment, but ld then places .text *after* ELF+PHDR
#   headers (SIZEOF_HEADERS). On our builds SIZEOF_HEADERS is 0x74 bytes, so:
#       0x9000 + 0x74 = 0x9074
#   This shifts the entry point to 0x9074, and grub-install correctly rejects the image.
#
# Fix:
#   Override GRUB to link with -Ttext instead, which pins the .text VMA/entry exactly at 0x9000
#   (independent of header size), restoring the layout GRUB expects.
#
# Note:
#   The error message mentions "ld.gold", but this occurs with ld.bfd as well; it is a generic GRUB
#   mislink diagnostic for i386-pc images.
#
# Implementation:
#   Pass TARGET_IMG_BASE_LDOPT='-Wl,-Ttext' on the make/make install invocations that produce/install i386-pc images.

RUN if [ "${ARCH}" = "x86-64" ]; then \
    make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} TARGET_IMG_BASE_LDOPT='-Wl,-Ttext' && \
    make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} TARGET_IMG_BASE_LDOPT='-Wl,-Ttext' install-strip DESTDIR=/grub-bios ; \
    fi
# Test the mkimage generation in case we have a misalignment on the kernel.img start entry point
RUN if [ "${ARCH}" = "x86-64" ]; then \
    /grub-bios/usr/bin/grub-mkimage \
      --directory '/grub-bios/usr/lib/grub/i386-pc' \
      --prefix= \
      --output '/core.img' \
      --format 'i386-pc' \
      ext2 part_gpt biosdisk ; \
    fi
# libiconv for shim build only, NOT NEEDED IN THE FINAL BUILD
FROM rsync AS iconv
ARG JOBS
ARG MAX_LOAD
COPY --from=sources-downloader /sources/downloads/libiconv.tar.gz /sources/
RUN mkdir -p /iconv
WORKDIR /sources
RUN tar -xf libiconv.tar.gz && mv libiconv-* iconv
WORKDIR /sources/iconv
RUN ./configure ${COMMON_CONFIGURE_ARGS} --disable-static --enable-shared
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install DESTDIR=/iconv

FROM rsync AS shim
ARG JOBS
ARG MAX_LOAD
COPY --from=libelf /libelf/ /
COPY --from=iconv /iconv/ /
COPY --from=sources-downloader /sources/downloads/shim.tar.bz2 /sources/
WORKDIR /sources
RUN tar -xf shim.tar.bz2 && mv shim-* shim
WORKDIR /sources/shim
RUN mkdir -p /shim/usr/share/efi/
# Fix the make.defaults to update the objcopy command to use the proper --output-target instead of --target as the flag has changed on binutils 2.46
# When a new shim version is released, this will be fixed (current shim version is 16.1)
# https://github.com/rhboot/shim/commit/c4665d282072df2ed8ab6ae1d5fa0de41e5db02f
RUN sed -i 's/--target efi-app-$(ARCH)/--output-target efi-app-$(ARCH)/' Make.defaults
# libgnuefi.a and libefi.a share one recipe but are written as two plain
# targets, so under -j make runs the gnu-efi sub-make twice at once and the
# two ar processes corrupt the archives. Make it a grouped target.
COPY patches/0001-shim-gnu-efi-grouped-target.patch .
RUN patch -p1 < 0001-shim-gnu-efi-grouped-target.patch
# Install it to a temp folder as the dir struct is terrible
# and we want it to be available at /usr/share/efi/shimXX.efi
# TEMP workaround, we should add our paths into the sdk so agent and aurora both search for the proper shim path
# Skip shim build for RISC-V as it doesn't have Secure Boot support yet
RUN if [ "${ARCH}" != "riscv64" ]; then \
    make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} EFIDIR=hadron ARCH=${BUILD_ARCH} DESTDIR=/tmp/shim install; \
    fi
RUN if [ ${ARCH} = "aarch64" ] ; then \
    mkdir -p /shim/usr/share/efi/aarch64 && cp /tmp/shim/boot/efi/EFI/BOOT/BOOTAA64.EFI /shim/usr/share/efi/aarch64/shim.efi ; \
    elif [ ${ARCH} = "riscv64" ] ; then \
    mkdir -p /shim/usr/share/efi/riscv64 ; \
    else \
    mkdir -p /shim/usr/share/efi/x86_64 && cp /tmp/shim/boot/efi/EFI/BOOT/BOOTX64.EFI /shim/usr/share/efi/x86_64/shim.efi ; \
    fi

FROM rsync AS tpm2-tss
ARG JOBS
ARG MAX_LOAD
RUN mkdir -p /tpm2-tss

COPY --from=pkgconfig /pkgconfig/ /
COPY --from=openssl /openssl/ /
COPY --from=jsonc /jsonc/ /
COPY --from=coreutils /coreutils /coreutils
RUN rsync -aHAX --keep-dirlinks  /coreutils/. /
COPY --from=libcap /libcap /libcap
RUN rsync -aHAX --keep-dirlinks  /libcap/. /
COPY --from=curl /curl/ /
COPY --from=util-linux /util-linux /util-linux
RUN rsync -aHAX --keep-dirlinks  /util-linux/. /
COPY --from=sources-downloader /sources/downloads/tpm2-tss.tar.gz /sources/

WORKDIR /sources
RUN tar -xf tpm2-tss.tar.gz && mv tpm2-tss-* tpm2-tss
WORKDIR /sources/tpm2-tss
RUN ./configure ${COMMON_CONFIGURE_ARGS}     --disable-fapi \
                                             --disable-policy \
                                             --disable-tcti-mssim \
                                             --disable-tcti-swtpm \
                                             --disable-tcti-libusb \
                                             --disable-tcti-pcap
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install DESTDIR=/tpm2-tss

FROM rsync AS libucontext
ARG JOBS
ARG MAX_LOAD
COPY --from=sources-downloader /sources/downloads/libucontext.tar.gz /sources/
RUN mkdir -p /libucontext
WORKDIR /sources
RUN tar -xf libucontext.tar.gz && mv libucontext-* libucontext
WORKDIR /sources/libucontext
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} ARCH=${BUILD_ARCH}
RUN make -s ARCH=${BUILD_ARCH} install DESTDIR=/libucontext

## systemd
## Try to build it at the end so we have most libraries already built
## Anything that depends on systemd should be built after this stage
FROM rsync AS systemd
ARG SBAT_DISTRO_VERSION

COPY --from=gperf /gperf/ /

COPY --from=util-linux /util-linux /util-linux
RUN rsync -aHAX --keep-dirlinks  /util-linux/. /

COPY --from=python-build /python/ /

COPY --from=openssl /openssl/ /

COPY --from=bash /bash /bash
RUN rsync -aHAX --keep-dirlinks  /bash/. /

COPY --from=coreutils /coreutils /coreutils
RUN rsync -aHAX --keep-dirlinks  /coreutils/. /

COPY --from=readline /readline/ /

COPY --from=libcap /libcap /libcap
RUN rsync -aHAX --keep-dirlinks  /libcap/. /

COPY --from=pkgconfig /pkgconfig/ /

COPY --from=libseccomp /libseccomp/ /

COPY --from=dbus /dbus/ /

COPY --from=pam /pam/ /

COPY --from=kmod /kmod/ /

COPY --from=xz /xz/ /

COPY --from=libffi /libffi/ /

# Cryptsetup for systemd-cryptsetup
COPY --from=cryptsetup /cryptsetup/ /

# jsonc for cryptsetup
COPY --from=jsonc /jsonc/ /

# mapper for cryptsetup
COPY --from=lvm2 /lvm2/ /

COPY --from=tpm2-tss /tpm2-tss/ /

COPY --from=libucontext /libucontext/ /

COPY --from=sources-downloader /sources/downloads/systemd.tar.gz /sources/
WORKDIR /sources
RUN tar -xf systemd.tar.gz && mv systemd-* systemd
RUN mkdir -p /systemd
RUN python3 -m pip install meson ninja jinja2 pyelftools

WORKDIR /sources/systemd

RUN /usr/bin/meson setup buildDir \
      ${COMMON_MESON_FLAGS} \
      -D dbus=enabled  \
      -D tpm2=enabled          \
      -D pam=enabled \
      -D libcryptsetup=enabled  \
      -D kmod=enabled \
      -D seccomp=enabled         \
      -D default-dnssec=no    \
      -D firstboot=false      \
      -D sysusers=true -D install-tests=false  -D tests=false -D fuzz-tests=false \
      -D kernel-install=false \
      -D ukify=false \
      -D ldconfig=false       \
      -D rpmmacrosdir=no      \
      -D gshadow=false        \
      -D idn=false            \
      -D nss-myhostname=false  \
      -D nss-systemd=false     \
      -D userdb=false         \
      -D nss-mymachines=disabled \
      -D nss-resolve=disabled   \
      -D utmp=false           \
      -D homed=disabled       \
      -D man=disabled         \
      -D mode=release         \
      -D pamconfdir=no        \
      -D dev-kvm-mode=0660    \
      -D nobody-group=nogroup \
      -D sysupdate=disabled   \
      -D repart=disabled \
      -D coredump=false \
      -D analyze=false \
      -D link-udev-shared=true \
      -D link-systemctl-shared=true \
      -D link-journalctl-shared=true \
      -D link-networkd-shared=true \
      -D link-timesyncd-shared=true \
      -D link-boot-shared=true \
      -D link-executor-shared=true \
      -D nspawn=disabled \
      -D portabled=false \
      -D storagetm=false \
      -D nsresourced=false \
      -D pstore=false \
      -D sysupdated=disabled \
      -D importd=false \
      -D ptybroker=disabled \
      -D storage=disabled \
      -D report=disabled \
      -D clonesetup=disabled \
      -D integritysetup=disabled \
      -D battery-check=disabled \
      -D varlink-monitord=false \
      -D mime=disabled \
      -D rust=disabled \
      -D libc=musl \
      -D urlify=false \
      -D ukify=disabled \
      -D bootloader=true -Defi=true \
      -D sbat-distro="Hadron" \
      -D sbat-distro-url="hadron-linux.io" \
      -Dsbat-distro-summary="Hadron Linux" \
      -Dsbat-distro-version="${SBAT_DISTRO_VERSION}"
RUN ninja -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} -C buildDir
RUN DESTDIR=/systemd ninja -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} -C buildDir install

FROM rsync AS dracut
ARG JOBS
ARG MAX_LOAD

COPY --from=pkgconfig /pkgconfig/ /
COPY --from=bash /bash /bash
RUN rsync -aHAX --keep-dirlinks  /bash/. /
COPY --from=coreutils /coreutils /coreutils
RUN rsync -aHAX --keep-dirlinks  /coreutils/. /

COPY --from=zstd /zstd/ /
COPY --from=zlib /zlib/ /
COPY --from=libcap /libcap /libcap
RUN rsync -aHAX --keep-dirlinks  /libcap/. /

COPY --from=openssl /openssl/ /
COPY --from=readline /readline/ /
COPY --from=kmod /kmod/ /
COPY --from=systemd /systemd/ /
COPY --from=fts /fts/ /
COPY --from=xz /xz/ /
COPY --from=libucontext /libucontext/ /

COPY --from=sources-downloader /sources/downloads/dracut.tar.gz /sources/
RUN mkdir -p /dracut
WORKDIR /sources
RUN tar -xf dracut.tar.gz && mv dracut-* dracut
WORKDIR /sources/dracut
## TODO: Fix this, it should be set everywhere already?
ENV CC=gcc
RUN ./configure --disable-asciidoctor --disable-documentation --prefix=/usr
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install DESTDIR=/dracut

## lvm2 for dmsetup, devmapper and so on
## We need to build it with systemd support so we can use it later with systemd rules and so on
## This helps when a device is unlocked to makle the mapper show the device right away
FROM rsync AS lvm2-systemd
ARG JOBS
ARG MAX_LOAD
COPY --from=pkgconfig /pkgconfig/ /
COPY --from=libaio /libaio/ /
COPY --from=readline /readline/ /
COPY --from=systemd /systemd/ /
COPY --from=libcap /libcap /libcap
RUN rsync -aHAX --keep-dirlinks  /libcap/. /
COPY --from=python-build  /python /python
RUN rsync -aHAX --keep-dirlinks  /python/. /
COPY --from=ca-certificates /ca-certificates/ /
COPY --from=openssl /openssl/ /
COPY --from=libucontext /libucontext/ /


COPY --from=sources-downloader /sources/downloads/lvm2.tgz /sources/
COPY --from=sources-downloader /sources/downloads/aports.tar.gz /sources/patches/

RUN mkdir -p /lvm2

# extract the aport patch to apply to lvm2
WORKDIR /sources/patches
RUN tar -xf aports.tar.gz && mv aports-* aport
WORKDIR /sources
RUN tar -xf lvm2.tgz && mv LVM2* lvm2
WORKDIR /sources/lvm2
# patch it
RUN patch -p1 < /sources/patches/aport/main/lvm2/fix-stdio-usage.patch
RUN ./configure --prefix=/usr --libdir=/usr/lib --enable-pkgconfig --enable-udev_sync --enable-udev_rules --with-udevdir=/usr/lib/udev/rules.d --enable-dmeventd
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install DESTDIR=/lvm2 && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install

## needed for dracut and other tools
FROM rsync AS multipath-tools
ARG JOBS
ARG MAX_LOAD
COPY --from=pkgconfig /pkgconfig/ /
# devmapper
COPY --from=lvm2-systemd /lvm2/ /

COPY --from=libucontext /libucontext/ /

## get libudev from systemd
COPY --from=systemd /systemd/ /

## libaio for multipathd
COPY --from=libaio /libaio/ /

## json-c for multipathd
COPY --from=jsonc /jsonc/ /

## urcu for multipathd
COPY --from=urcu /urcu/ /

## util-linux for libmount.so
COPY --from=util-linux /util-linux /util-linux
RUN rsync -aHAX --keep-dirlinks  /util-linux/. /

## libcap
COPY --from=libcap /libcap /libcap
RUN rsync -aHAX --keep-dirlinks  /libcap/. /

COPY --from=pax-utils /pax-utils/ /

COPY --from=sources-downloader /sources/downloads/multipath-tools.tar.gz /sources/
RUN mkdir -p /multipath-tools
WORKDIR /sources
RUN tar -xf multipath-tools.tar.gz && mv multipath-tools-* multipath-tools
WORKDIR /sources/multipath-tools
ENV CC="gcc"
# Set lib to /lib so it works in initramfs as well
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} sysconfdir="/etc" configdir="/etc/multipath/conf.d" LIB=/lib
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} SYSTEMDPATH=/lib LIB=/lib install DESTDIR=/multipath-tools
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} LIB=/lib install
RUN rm -Rf /multipath/usr/share/man

## dbus second pass pass with systemd support, so we can have a working systemd and dbus
FROM python-build AS dbus-systemd
ARG JOBS
ARG MAX_LOAD
COPY --from=expat /expat/ /
COPY --from=pkgconfig /pkgconfig/ /
COPY --from=systemd /systemd/ /
COPY --from=libcap /libcap /libcap
RUN rsync -aHAX --keep-dirlinks  /libcap/. /
COPY --from=libucontext /libucontext/ /
COPY --from=sources-downloader /sources/downloads/dbus.tar.xz /sources/
# install target
RUN mkdir -p /dbus
WORKDIR /sources
RUN pip3 install meson ninja
RUN tar -xf dbus.tar.xz && mv dbus-* dbus
WORKDIR /sources/dbus
RUN meson setup buildDir ${COMMON_MESON_FLAGS}
RUN DESTDIR=/dbus ninja -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} -C buildDir install

## final build of pam with systemd support
FROM python-build AS pam-systemd
ARG JOBS
ARG MAX_LOAD
COPY --from=pkgconfig /pkgconfig/ /
COPY --from=openssl /openssl/ /
COPY --from=readline /readline/ /
COPY --from=bash /bash /bash
RUN rsync -aHAX --keep-dirlinks  /bash/. /
COPY --from=util-linux /util-linux /util-linux
RUN rsync -aHAX --keep-dirlinks  /util-linux/. /
COPY --from=libcap /libcap /libcap
RUN rsync -aHAX --keep-dirlinks  /libcap/. /
COPY --from=systemd /systemd/ /
COPY --from=libucontext /libucontext/ /
COPY --from=sources-downloader /sources/downloads/pam.tar.xz /sources/
RUN mkdir -p /pam
WORKDIR /sources
RUN tar -xf pam.tar.xz && mv Linux-PAM-* linux-pam
WORKDIR /sources/linux-pam
RUN pip3 install meson ninja
RUN meson setup buildDir ${COMMON_MESON_FLAGS}
RUN DESTDIR=/pam ninja -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} -C buildDir install
COPY files/pam/* /pam/etc/pam.d/
## We are using the pam_shells.so module in a few places, so we need a proper /etc/shells file
COPY files/shells /pam/etc/shells
RUN chmod 644 /pam/etc/shells

## cracklib supplies the FascistCheck routine libpwquality links against
## for CIS L1 5.4.1 password quality checks in pam_pwquality. The
## dictionary has to be compiled and shipped: without pw_dict every
## FascistCheck call fails with "error loading dictionary", pam_pwquality
## rejects every new password and a non-root user cannot change theirs.
## The upstream install target does not produce it, because
## create-cracklib-dict pipes the plain word list through gzip and
## writes nothing, so cracklib-packer builds it directly below.
FROM rsync AS cracklib
ARG JOBS
ARG MAX_LOAD
COPY --from=zlib /zlib/ /
COPY --from=sources-downloader /sources/downloads/cracklib.tar.bz2 /sources/
RUN mkdir -p /cracklib
WORKDIR /sources
RUN tar -xf cracklib.tar.bz2 && mv cracklib-* cracklib
WORKDIR /sources/cracklib
RUN ./configure ${COMMON_CONFIGURE_ARGS} --prefix=/usr --sysconfdir=/etc --without-python --disable-nls
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install DESTDIR=/cracklib
RUN sort -u /cracklib/usr/share/cracklib/cracklib-small | LD_LIBRARY_PATH=/cracklib/usr/lib /cracklib/usr/sbin/cracklib-packer /cracklib/usr/share/cracklib/pw_dict

## libpwquality supplies pam_pwquality.so, the module CIS L1 5.4.1
## expects in the password stack. Runtime configuration lives at
## /etc/security/pwquality.conf; libpwquality ships its own defaults
## there which a later cloud-config stage may replace. Python bindings
## are disabled to keep the pwmake helper and swig runtime out of the
## final image; nothing on Hadron reads pwquality from Python.
FROM rsync AS libpwquality
ARG JOBS
ARG MAX_LOAD
COPY --from=pkgconfig /pkgconfig/ /
COPY --from=pam-systemd /pam/ /
COPY --from=cracklib /cracklib/ /
COPY --from=sources-downloader /sources/downloads/libpwquality.tar.bz2 /sources/
RUN mkdir -p /libpwquality
WORKDIR /sources
RUN tar -xf libpwquality.tar.bz2 && mv libpwquality-* libpwquality
WORKDIR /sources/libpwquality
## LIBS=-lpam works around a bug in libpwquality's configure.ac: the
## AC_CHECK_FUNC probe for pam_modutil_check_user_in_passwd runs before
## PAM_LIBS is added to LIBS, so on musl the modern helper is never
## detected and pam_pwquality.c falls back to fgetpwent_r, which musl
## does not implement. Forcing -lpam into LIBS for the whole configure
## run lets the probe link and pick up the helper (present in
## linux-pam >= 1.5.0, so shipped by hadron's PAM 1.7.2).
RUN LIBS="-lpam" ./configure ${COMMON_CONFIGURE_ARGS} --prefix=/usr --sysconfdir=/etc --libdir=/usr/lib --disable-python-bindings --disable-nls
## libpwquality 1.5.0 stopped shipping the generated pam_pwquality.8 in its
## release tarball (1.4.5 still has it). When the page is missing, make
## rebuilds it from the .pod source with a rule that needs bash and
## pod2man, and this stage has neither. Pass the man page list explicitly
## and add pam_pwquality.8 only when the tarball ships it, so the build
## works on both versions without pulling bash and perl in.
RUN MANS="pwmake.1 pwscore.1 pwquality.conf.5 pwquality.3"; \
    if [ -f doc/man/pam_pwquality.8 ]; then MANS="${MANS} pam_pwquality.8"; fi; \
    make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} dist_man_MANS="${MANS}" && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} dist_man_MANS="${MANS}" install DESTDIR=/libpwquality

# Shadow with systemd support via PAM
FROM shadow-base AS shadow-systemd
ARG JOBS
ARG MAX_LOAD
COPY --from=pam-systemd /pam/ /
COPY --from=libucontext /libucontext/ /
COPY --from=systemd /systemd/ /
COPY --from=sources-downloader /sources/downloads/shadow.tar.xz /sources/
RUN mkdir -p /shadow
WORKDIR /sources
RUN tar -xf shadow.tar.xz && mv shadow-* shadow
WORKDIR /sources/shadow
RUN ./configure ${COMMON_CONFIGURE_ARGS} --sysconfdir=/etc --without-libbsd --disable-nls
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} exec_prefix=/usr pamddir= install DESTDIR=/shadow && make exec_prefix=/usr pamddir= -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install

FROM rsync AS sudo-base

COPY --from=pkgconfig /pkgconfig/ /
COPY --from=readline /readline/ /
COPY --from=bash /bash /bash
RUN rsync -aHAX --keep-dirlinks  /bash/. /
COPY --from=pax-utils /pax-utils/ /

FROM sudo-base AS sudo-systemd
ARG JOBS
ARG MAX_LOAD
COPY --from=pam-systemd /pam/ /
COPY --from=libucontext /libucontext/ /
COPY --from=sources-downloader /sources/downloads/sudo.tar.gz /sources/
RUN mkdir -p /sudo
WORKDIR /sources
RUN tar -xf sudo.tar.gz && mv sudo-* sudo
WORKDIR /sources/sudo
RUN ./configure ${COMMON_CONFIGURE_ARGS} --libexecdir=/usr/lib --with-pam --disable-nls --with-secure-path --with-env-editor --with-passprompt="[sudo] password for %p: "
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install DESTDIR=/sudo && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install

FROM sudo-base AS sudo
ARG JOBS
ARG MAX_LOAD
COPY --from=pam /pam/ /
COPY --from=sources-downloader /sources/downloads/sudo.tar.gz /sources/
RUN mkdir -p /sudo
WORKDIR /sources
RUN tar -xf sudo.tar.gz && mv sudo-* sudo
WORKDIR /sources/sudo
RUN ./configure ${COMMON_CONFIGURE_ARGS} --libexecdir=/usr/lib --with-pam --disable-nls --with-secure-path --with-env-editor --with-passprompt="[sudo] password for %p: "
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install DESTDIR=/sudo && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install

FROM python-build AS openscsi
ARG JOBS
ARG MAX_LOAD
# Wee need cmake, libkmod, liblzma, mount, systemd, perl
COPY --from=cmake /cmake/ /
COPY --from=kmod /kmod/ /
COPY --from=xz /xz/ /
COPY --from=util-linux /util-linux /util-linux
RUN rsync -aHAX --keep-dirlinks  /util-linux/. /
COPY --from=systemd /systemd/ /
COPY --from=perl /perl/ /
COPY --from=libcap /libcap /libcap
RUN rsync -aHAX --keep-dirlinks  /libcap/. /
COPY --from=libucontext /libucontext/ /

COPY --from=sources-downloader /sources/downloads/openscsi.tar.gz /sources/
RUN pip3 install meson ninja
RUN mkdir -p /openscsi
WORKDIR /sources
RUN tar -xf openscsi.tar.gz && mv open-iscsi-* openscsi
WORKDIR /sources/openscsi
RUN meson setup buildDir ${COMMON_MESON_FLAGS} --optimization 3 -D isns=disabled
RUN DESTDIR=/openscsi ninja -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} -C buildDir install && ninja -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} -C buildDir install

FROM rsync AS bc
ARG JOBS
ARG MAX_LOAD
COPY --from=readline /readline/ /
COPY --from=sources-downloader /sources/downloads/bc.tar.xz /sources/
WORKDIR /sources
RUN tar -xf bc.tar.xz && mv bc-* bc
WORKDIR /sources/bc
RUN ./configure --prefix=/usr -G -Os -N
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} && make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install DESTDIR=/bc

FROM rsync AS pcre2
ARG JOBS
ARG MAX_LOAD
WORKDIR /sources
COPY --from=sources-downloader /sources/downloads/pcre2.tar.gz /sources/
RUN tar -xf pcre2.tar.gz && mv pcre2-* pcre2
WORKDIR /sources/pcre2
RUN ./configure ${COMMON_CONFIGURE_ARGS} --enable-utf --enable-unicode-properties --disable-dependency-tracking
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}}
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install DESTDIR=/pcre2

FROM python-build AS glib2
ARG JOBS
ARG MAX_LOAD
COPY --from=pcre2 /pcre2/ /
COPY --from=libffi /libffi/ /
WORKDIR /sources
COPY --from=sources-downloader /sources/downloads/glib.tar.xz /sources/
RUN tar -xf glib.tar.xz && mv glib-* glib
WORKDIR /sources/glib
RUN pip3 install meson ninja
RUN meson setup buildDir ${COMMON_MESON_FLAGS} -Dselinux=disabled -Dxattr=false \
    -Dlibmount=disabled -Dman-pages=disabled -Ddtrace=disabled -Dsystemtap=disabled -Dsysprof=disabled \
    -Ddocumentation=false -Dtests=false -Dinstalled_tests=false -Dnls=disabled \
    -Dglib_debug=disabled -Dglib_assert=false -Dglib_checks=false -Dlibelf=disabled \
    -Dintrospection=disabled
RUN DESTDIR=/glib2 ninja -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} -C buildDir install

FROM automake AS libmspack
ARG JOBS
ARG MAX_LOAD
COPY --from=libtool /libtool/ /
WORKDIR /sources
COPY --from=sources-downloader /sources/downloads/mspack.tar.gz /sources/
RUN tar -xf mspack.tar.gz && mv libmspack-* mspack
WORKDIR /sources/mspack/libmspack
RUN autoreconf -i -W all -v
RUN ./configure ${COMMON_CONFIGURE_ARGS}
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}}
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install DESTDIR=/libmspack


# On cloud images, build and ship open-vm-tools and qemu-guest-agent
# qemu-ga — only the guest agent target
FROM python-build AS qemu-guest-agent
ARG JOBS
ARG MAX_LOAD
COPY --from=pcre2 /pcre2/ /
COPY --from=libffi /libffi/ /
COPY --from=glib2 /glib2/ /
COPY --from=flex /flex/ /
COPY --from=bison /bison/ /
WORKDIR /sources
RUN pip3 install meson ninja
COPY --from=sources-downloader /sources/downloads/qemu.tar.xz /sources/
RUN tar -xf qemu.tar.xz && mv qemu-* qemu
WORKDIR /sources/qemu
# --without-default-features flips every --enable-FEATURE off; we then only
# turn the guest agent back on. Net effect: no qemu-system-*, qemu-img,
# qemu-user, TCG, KVM, slirp, vnc, pixman, gnutls, etc. Anything pulled in
# transitively by qemu-ga (glib2, qemuutil, qapi-gen) is still built.
#
# No --cross-prefix / --host: each hadron-toolchain image is single-arch
# (one tag per arch — `hadron-toolchain:main-{amd64,arm64,riscv64}`), so
# qemu's configure sees a native build and uses plain `cc` / `strip` /
# `pkg-config`. (QEMU's configure ignores autotools-style --host anyway,
# and --cross-prefix would demand a full set of prefixed binutils that the
# toolchain image doesn't ship — the autotools stages above only get away
# with --host=${TARGET} because autotools uses the prefix as a *hint*.)
#
# --disable-install-blobs is NOT a feature flag (it lives in "Advanced
# options"), so --without-default-features doesn't kill it; left enabled
# qemu's meson probes for `bzip2` which the toolchain doesn't have.
#
# --enable-fdt=disabled prevents meson from git-cloning the dtc subproject
# when libfdt isn't on the system (it would always be missing here).
RUN ./configure \
      --prefix=/usr \
      --without-default-features --without-default-devices --disable-coroutine-pool \
      --disable-install-blobs \
      --enable-fdt=disabled \
      --enable-guest-agent --disable-tcg
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} qemu-ga
# Stage the binary + the upstream systemd unit into /output with the standard layout.
RUN install -Dm755 build/qga/qemu-ga /output/usr/bin/qemu-ga
RUN install -Dm644 contrib/systemd/qemu-guest-agent.service /output/usr/lib/systemd/system/qemu-guest-agent.service

# open-vm-tools
# requires python3 for some after-install scripts
FROM python-build AS open-vm-tools-build
ARG JOBS
ARG MAX_LOAD
COPY --from=pcre2 /pcre2/ /
COPY --from=libffi /libffi/ /
COPY --from=glib2 /glib2/ /
COPY --from=libmspack /libmspack/ /libmspack
RUN rsync -aHAX --keep-dirlinks  /libmspack/. /
COPY --from=libtool /libtool/ /
COPY --from=autoconf /autoconf/ /
COPY --from=automake /automake/ /
COPY --from=m4 /m4/ /
COPY --from=perl /perl/ /
COPY --from=pkgconfig /pkgconfig/ /
COPY --from=libtirpc /libtirpc/ /
# We need rpcgen from nfs-utils
COPY --from=nfs-utils /nfs-utils /nfs-utils
RUN rsync -aHAX --keep-dirlinks  /nfs-utils/. /
# Use proper patch as busybox one does not do proper fuzzing
COPY --from=patch /patch/ /
COPY --from=sources-downloader /sources/downloads/aports.tar.gz /sources/patches/
COPY --from=sources-downloader /sources/downloads/open-vm-tools.tar.gz /sources/
# extract the aport patch to apply to lvm2
WORKDIR /sources/patches
RUN tar -xf aports.tar.gz && mv aports-* aport
WORKDIR /sources/
RUN tar -xf open-vm-tools.tar.gz && mv open-vm-tools-* open-vm-tools
WORKDIR /sources/open-vm-tools
# Its patching time!
# we should really get with alpine and postmarketOS and try to push some of this patches upstream because this is a shame
RUN patch -p1 < /sources/patches/aport/community/open-vm-tools/0002-open-vm-tools-Add-disable-werror-configure-option.patch
RUN patch -p1 < /sources/patches/aport/community/open-vm-tools/0003-Do-not-assume-that-linux-and-gnu-libc-are-the-same-t.patch
RUN patch -p1 < /sources/patches/aport/community/open-vm-tools/0004-Use-configure-test-for-struct-timespec.patch
RUN patch -p1 < /sources/patches/aport/community/open-vm-tools/0005-Fix-definition-of-ALLPERMS-and-ACCESSPERMS.patch
RUN patch -p1 < /sources/patches/aport/community/open-vm-tools/0006-Use-configure-to-test-for-feature-instead-of-platfor.patch
RUN patch -p1 < /sources/patches/aport/community/open-vm-tools/0007-Use-configure-test-for-sys-stat.h-include.patch
RUN patch -p1 < /sources/patches/aport/community/open-vm-tools/0008-Rename-poll.h-to-vm_poll.h.patch
RUN patch -p1 < /sources/patches/aport/community/open-vm-tools/0010-use-posix-strerror_r-unless-gnu.patch
RUN patch -p1 < /sources/patches/aport/community/open-vm-tools/0011-use-off64_t-instead-of-loff_t.patch
RUN patch -p1 < /sources/patches/aport/community/open-vm-tools/snprintf.patch
RUN patch -p1 < /sources/patches/aport/community/open-vm-tools/strerror_r.patch
RUN patch -p1 < /sources/patches/aport/community/open-vm-tools/mock-res_ninit-and-res_nclose.patch

WORKDIR /sources/open-vm-tools/open-vm-tools
RUN autoreconf -if
# Patch vm tools to recognize Hadron
RUN sed -i '/#define STR_OS_ARCH/a\#define STR_OS_HADRON              "Hadron"' lib/include/guest_os.h
RUN sed -i '/{ "gentoo", *STR_OS_GENTOO, *HostinfoGenericSetShortName },/a\{ "hadron",              STR_OS_HADRON,             HostinfoGenericSetShortName },' lib/misc/hostinfoPosix.c
RUN ./configure ${COMMON_CONFIGURE_ARGS} --disable-glibc-check --disable-multimon --without-gtk4 --without-gtk3 --without-fuse --without-dnet \
    --without-xerces --without-icu --without-kernel-modules --without-pam --disable-werror --disable-containerinfo --without-x
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}}
RUN make -s -j${JOBS} ${MAX_LOAD:+-l${MAX_LOAD}} install DESTDIR=/output


# riscv64 currently skips open-vm-tools; keep /output so downstream COPY works
FROM scratch AS open-vm-tools-riscv64
WORKDIR /output

# Map build arches to the stage consumed by cloud-tools
FROM open-vm-tools-build AS open-vm-tools-amd64
FROM open-vm-tools-build AS open-vm-tools-arm64
FROM open-vm-tools-${TARGETARCH} AS open-vm-tools


FROM rsync AS cloud-tools
WORKDIR /tools
COPY --from=open-vm-tools /output /tools
COPY --from=qemu-guest-agent /output /tools
# Runtime deps
COPY --from=glib2 /glib2 /glib2
# Do some cleanup under glib2 before copying, we just need the runtime stuff, not binaries and headers and whatnot
# /usr/local/include provides headers
# /usr/local/bin provides several glib binaries that we dont need for now
RUN rm -Rf /glib2/usr/local/include /glib2/usr/local/bin /glib2/usr/local/libexec
RUN rsync -aHAX --keep-dirlinks  /glib2/. /tools
COPY --from=libffi /libffi /libffi
RUN rsync -aHAX --keep-dirlinks  /libffi/. /tools
COPY --from=pcre2 /pcre2 /pcre2
RUN rsync -aHAX --keep-dirlinks  /pcre2/. /tools

# In default images (no cloud) we dont add any extra tools for now)
FROM scratch AS default-tools
# create the dir at least so the copy doesnt fail
WORKDIR /tools
# Base system tools for default images. Cloud images do not get these.
# libmnl and libnftnl (nft's libraries) are copied into the image directly.
COPY --from=nftables /nftables/ /tools/
COPY --from=wireguard-tools /wireguard-tools/ /tools/
COPY --from=cifs-utils /cifs-utils/ /tools/
COPY --from=iproute2 /iproute2/ /tools/
# Keep the services of these tools off until an operator enables them.
COPY files/systemd/80-hadron-base-tools.preset /tools/usr/lib/systemd/system-preset/80-hadron-base-tools.preset

# Target to copy from
FROM ${KERNEL_TYPE}-tools AS extra-tools
# no-op

## Build image with all the deps on it
## Busybox provides the following tools for the final images:
# Needed to build initramfs under grub variants
# awk
# cpio
# gzip # this is not strictly needed
# pkill
# sed
# cool utils to have for easy management and utility:
# free
# clear
# lsof
# more
# ps
# watch
# which
# ip
# tree
# really needed in the system and the actual ones are too big:
# tar
# vi
FROM stage1 AS full-toolchain-merge
## Prepare rsync to work
COPY --link --from=rsync /rsync /
COPY --link --from=attr /attr /
COPY --link --from=acl /acl /
COPY --link --from=zstd /zstd /
COPY --link --from=zlib /zlib /
COPY --link --from=lz4 /lz4 /
COPY --link --from=xxhash /xxhash /

# Base skeleton
COPY --from=skeleton /sysroot /merge

# Now prepare a merged directory with all the built tools
COPY --from=busybox /sysroot /busybox
RUN rsync -aHAX --keep-dirlinks  /busybox/. /merge
COPY --from=cmake /cmake/ /merge/
COPY --from=kmod /kmod/ /merge/
COPY --from=xz /xz/ /merge/
COPY --from=util-linux /util-linux /util-linux
RUN rsync -aHAX --keep-dirlinks  /util-linux/. /merge
COPY --from=systemd /systemd/ /merge/
COPY --from=perl /perl/ /merge/
COPY --from=libcap /libcap /libcap
RUN rsync -aHAX --keep-dirlinks  /libcap/. /merge
COPY --from=pam-systemd /pam/ /merge/
COPY --from=cracklib /cracklib/ /merge/
COPY --from=libpwquality /libpwquality/ /merge/
COPY --from=pkgconfig /pkgconfig/ /merge/
COPY --from=readline /readline/ /merge/
COPY --from=bash /bash /bash
RUN rsync -aHAX --keep-dirlinks  /bash/. /merge
COPY --from=pax-utils /pax-utils/ /merge/
COPY --from=readline /readline/ /merge/
COPY --from=openssl /openssl/ /merge/
COPY --from=bison /bison/ /merge/
COPY --from=flex /flex/ /merge/
COPY --from=m4 /m4/ /merge/
COPY --from=lvm2-systemd /lvm2/ /merge/
COPY --from=gawk /gawk/ /merge/
COPY --from=jsonc /jsonc/ /merge/
COPY --from=libaio /libaio/ /merge/
COPY --from=coreutils /coreutils /coreutils
RUN rsync -aHAX --keep-dirlinks  /coreutils/. /merge
COPY --from=expat /expat/ /merge/
COPY --from=zlib /zlib/ /merge/
COPY --from=zstd /zstd/ /merge/
COPY --from=fts /fts/ /merge/
COPY --from=autoconf /autoconf/ /merge/
COPY --from=automake /automake/ /merge/
COPY --from=pkgconfig /pkgconfig/ /merge/
COPY --from=libseccomp /libseccomp/ /merge/
COPY --from=dbus /dbus/ /merge/
COPY --from=python-build /python/ /merge/
COPY --from=acl /acl/ /merge/
COPY --from=ca-certificates /ca-certificates/ /merge/
COPY --from=curl /curl/ /merge/
COPY --from=rsync /rsync/ /merge/
COPY --from=gcc-stage0 /sysroot /gcc
RUN rsync -aHAX --keep-dirlinks /gcc/. /merge
# Take libc from the musl stage, not musl-stage0: only the musl stage carries
# the CVE-2026-107891 regcomp patch, and the toolchain image must ship the
# same libc as the OS image.
COPY --from=musl /sysroot /musl
RUN rsync -aHAX --keep-dirlinks /musl/. /merge
COPY --from=make-stage0 /sysroot /make
RUN rsync -aHAX --keep-dirlinks /make/. /merge
COPY --from=binutils-stage0 /sysroot /binutils
RUN rsync -aHAX --keep-dirlinks /binutils/. /merge
COPY --from=attr /attr/ /merge/
COPY --from=busybox /sysroot /busybox
RUN rsync -aHAX --keep-dirlinks  /busybox/. /merge
COPY --from=libffi /libffi/ /merge/
COPY --from=lz4 /lz4/ /merge/
COPY --from=xxhash /xxhash/ /merge/
COPY --from=libxml /libxml/ /merge/
COPY --from=grep /grep/ /merge/
COPY --from=diffutils /diffutils/ /merge/
## Kernel but only the headers
COPY --from=kernel-headers /linux-headers/ /linux-headers
RUN rsync -aHAX --keep-dirlinks  /linux-headers/. /merge/usr/
COPY --from=findutils /findutils/ /merge/
COPY --from=gzip /gzip/ /merge/
COPY --from=shadow-systemd /shadow/ /merge/
COPY --from=libtool /libtool/ /merge/
COPY --from=patch /patch/ /merge/

COPY --from=kernel-misc /output /merge/usr/share/kernel-misc
COPY --from=bc /bc /merge
COPY --from=libelf /libelf /merge
COPY --from=tpm2-tss /tpm2-tss /merge
COPY --from=hadron-splash /hadron-splash/hadron-splash /merge/bin/hadron-splash

FROM scratch AS toolchain
# These are the default values for the toolchain
# Set them so anything using the toolchain will use the default values
ARG VENDOR="hadron"
ENV VENDOR=${VENDOR}
ARG ARCH="x86-64"
ENV ARCH=${ARCH}
ARG BUILD_ARCH="x86_64"
ENV BUILD_ARCH=${BUILD_ARCH}
ENV TARGET=${BUILD_ARCH}-${VENDOR}-linux-musl
ENV BUILD=${BUILD_ARCH}-pc-linux-musl
ENV COMMON_CONFIGURE_ARGS="--quiet --prefix=/usr --host=${TARGET} --build=${TARGET} --enable-lto --enable-shared --disable-static"
# Standard aggressive size optimization flags
ENV CFLAGS="-Os -pipe -fomit-frame-pointer -fno-unroll-loops -fno-asynchronous-unwind-tables -ffunction-sections -fdata-sections -flto=auto"
ENV LDFLAGS="-Wl,--gc-sections -Wl,--as-needed -flto=auto"
# Point to GCC wrappers so it understand the lto=auto flags
ENV AR="gcc-ar"
ENV NM="gcc-nm"
ENV RANLIB="gcc-ranlib"
ENV M4="/usr/bin/m4"
ENV COMMON_MESON_FLAGS="--prefix=/usr --libdir=lib --buildtype=minsize -Dstrip=true"
SHELL ["/bin/bash", "-c"]
COPY --from=full-toolchain-merge /merge /.
RUN ln -s /bin/bash /bin/sh
RUN ln -s /usr/bin/gcc /usr/bin/cc
## Symlink ld-musl-$ARCH.so to /bin/ldd to provide ldd functionality
RUN if [ "${BUILD_ARCH}" == "aarch64" ]; then \
    ln -s /lib/ld-musl-aarch64.so.1 /bin/ldd; \
    elif [ "${BUILD_ARCH}" == "riscv64" ]; then \
    ln -s /lib/ld-musl-riscv64.so.1 /bin/ldd; \
    else \
    ln -s /lib/ld-musl-x86_64.so.1 /bin/ldd; \
    fi
# Declared here, not at the top of the stage: a declared ARG enters the environment
# of every RUN below it, so a different VERSION would change the cache key of all
# the steps above.
ARG VERSION
RUN echo "VERSION_ID=\"${VERSION}\"" >> /etc/os-release
CMD ["/bin/bash", "-l"]

########################################################
#
# Stage 2 - Building the final image
#
########################################################
# stage-merge will merge all the built packages into a single directory
FROM stage0files AS stage2-merge

RUN apk add rsync pax-utils


COPY --from=skeleton /sysroot /skeleton

## Musl
COPY --from=musl /sysroot /musl
RUN rsync -aHAX --keep-dirlinks  /musl/. /skeleton/

## BUSYBOX
COPY --from=busybox /sysroot /busybox
RUN rsync -avHAX --keep-dirlinks  /busybox/. /skeleton/

## coreutils
COPY --from=coreutils /coreutils /coreutils
RUN rsync -aHAX --keep-dirlinks  /coreutils/. /skeleton/

## CURL
COPY --from=curl /curl/ /skeleton/

## ca-certificates
COPY --from=ca-certificates /ca-certificates/ /skeleton/

## time zone database (kairos-io/kairos#5528)
COPY --from=tzdata /tzdata/ /skeleton/

## bash
COPY --from=bash /bash /bash
RUN rsync -aHAX --keep-dirlinks  /bash/. /skeleton/

## readline
COPY --from=readline /readline/ /skeleton/

## acl
COPY --from=acl /acl/ /skeleton/

## attr
COPY --from=attr /attr/ /skeleton/

## findutils
COPY --from=findutils /findutils/ /skeleton/

## grep
COPY --from=grep /grep/ /skeleton/

## zstd
COPY --from=zstd /zstd/ /skeleton/

## libz
COPY --from=zlib /zlib/ /skeleton/

## libcap
COPY --from=libcap /libcap /libcap
RUN rsync -aHAX --keep-dirlinks  /libcap/. /skeleton/

## util-linux
COPY --from=util-linux /util-linux /util-linux
RUN rsync -aHAX --keep-dirlinks  /util-linux/. /skeleton/

## libexpat
COPY --from=expat /expat/ /skeleton/

## libaio for io asynchronous operations
COPY --from=libaio /libaio/ /skeleton/

## rsync
COPY --from=rsync /rsync/ /skeleton/

COPY --from=lz4 /lz4/ /skeleton/

## xxhash needed by rsync
COPY --from=xxhash /xxhash/ /skeleton/

## kbd for loadkeys support
COPY --from=kbd /kbd/ /skeleton/

# This is mostly for debugging purposes, not needed for final image
# This provides scanelf needed by ldconfig
#COPY --from=pax-utils /pax-utils /pax-utils
#RUN rsync -aHAX --keep-dirlinks  /pax-utils/. /skeleton

## Copy ldconfig from alpine musl
#COPY --from=sources-downloader /sources/downloads/aports.tar.gz /
#RUN tar xf /aports.tar.gz && mv aports-* aports
#RUN cp /aports/main/musl/ldconfig /skeleton/usr/bin/ldconfig
# make sure they are both executable
#RUN chmod 755 /skeleton/sbin/ldconfig

## OpenSSL
COPY --from=openssl /openssl/ /skeleton/

COPY --from=hadron-splash /hadron-splash/hadron-splash /skeleton/bin/hadron-splash

# TODO: Do we need sudo in the container image?
## Cleanup

# We don't need headers
RUN rm -rf /skeleton/usr/include
# Remove man files
RUN rm -rf /skeleton/usr/share/man
RUN rm -rf /skeleton/usr/local/share/man
# Remove docs
RUN rm -rf /skeleton/usr/share/doc
RUN rm -rf /skeleton/usr/share/info
RUN rm -rf /skeleton/usr/share/local/info
# Remove static libs
RUN find /skeleton -name '*.a' -delete

# Strip binaries
RUN find /skeleton -type f ! -name 'fips.so' -print0 | xargs -0 scanelf --nobanner --osabi --etype "ET_DYN,ET_EXEC" --format "%F" | xargs -r strip --strip-unneeded


# Remove python artifacts
RUN find /skeleton -name "*.pyc" -delete
RUN find /skeleton -name "__pycache__" -type d -exec rm -rf {} +

# Container base image, it has the minimal required to run as a container
# ------------------------------------------------------------------------------
# Component version manifests (container.json, full-image-*.json), one file per
# variant, COPYd by the final images below into /usr/lib/hadron/components.json.
#
# Generated inside the build rather than on the host, so a plain `docker build .`
# on a fresh clone works: nothing under gen/ is committed (.gitignore), and the
# COPYs used to read from the build context, so only `make build-hadron` (which
# depends on the gen-components target) could satisfy them.
#
# hack/gen-components.sh reads exactly two inputs — the ARG *_VERSION defaults in
# this Dockerfile and the version_arg -> package-name map in sources.yaml — and
# uses only sh/awk/grep/sed, so the whole generator fits in an alpine stage.
# The flat format carries no ref/commit/date metadata, so the output here is
# byte-identical to what the host step produced.
# ------------------------------------------------------------------------------

FROM alpine-base AS components-manifest
WORKDIR /src
COPY Dockerfile sources.yaml ./
COPY hack/gen-components.sh hack/gen-manifests.sh hack/
RUN sh hack/gen-manifests.sh --format flat --out-dir /gen/components --quiet


FROM scratch AS container
ARG ARCH
COPY --from=stage2-merge /skeleton /
SHELL ["/bin/bash", "-c"]
## Link sh to bash
RUN ln -s /bin/bash /bin/sh
## Symlink ld-musl-$ARCH.so to /bin/ldd to provide ldd functionality
RUN if [ "${ARCH}" == "aarch64" ]; then \
    ln -s /lib/ld-musl-aarch64.so.1 /bin/ldd; \
    elif [ "${ARCH}" == "riscv64" ]; then \
    ln -s /lib/ld-musl-riscv64.so.1 /bin/ldd; \
    else \
    ln -s /lib/ld-musl-x86_64.so.1 /bin/ldd; \
    fi
# Set the version here as otherwise its easy to invalidate the cache with a version change.
# It is declared here, not at the top of the stage, for the same reason: a declared ARG
# enters the environment of every RUN below it.
ARG VERSION
RUN echo "VERSION_ID=\"${VERSION}\"" >> etc/os-release
# Per-image component manifest (generated by the components-manifest stage).
COPY --from=components-manifest /gen/components/container.json /usr/lib/hadron/components.json
CMD ["/bin/bash", "-l"]

# Target that tests to see if the binaries work or we are missing some libs
FROM container AS container-test
RUN bash --version
RUN curl --version
RUN rsync --version
RUN grep --version
RUN find --version
RUN zstd --version
RUN xxhsum --version
RUN lz4 --version
RUN ls --version
RUN attr -l /bin/bash
RUN getfacl --version
RUN setfacl --version
RUN busybox --list
RUN openssl version
## /bin/ldd is a symlink to the musl loader for this architecture, so this
## fails if the container stage did not read ARCH (kairos-io/kairos#5415).
RUN ldd /bin/bash

# full-image-merge-base is where we prepare stuff for the final image
# more complete, this has systemd, sudo, openssh, iptables, kernel, etc..
FROM alpine-base AS full-image-merge-base

COPY --from=openssl /openssl/ /skeleton/

## openssh
COPY --from=openssh /openssh/ /skeleton/

# kernel and modules, both from the single `kernel` stage. They are signed with the fixed
# module signing key (kernel-module-signing), so a vmlinuz and modules from two builds of the
# same key still load.
COPY --from=kernel /kernel/ /skeleton/boot/
COPY --from=kernel /modules/lib/modules/ /skeleton/lib/modules

# Signed wireless regulatory database for the cfg80211 module, installed into
# /usr/lib/firmware where the kernel firmware loader finds it.
COPY --from=wireless-regdb /wireless-regdb/ /skeleton/

COPY --from=sudo-systemd /sudo/ /skeleton/

# Iptables is needed to support k8s
COPY --from=iptables /iptables/ /skeleton/

# For iptables-nft backend
COPY --from=libmnl /libmnl/ /skeleton/
COPY --from=libnftnl /libnftnl/ /skeleton/

## conntrack-tools (conntrack + conntrackd) for k8s/kube-proxy; baremetal-only, not in container base
COPY --from=libnfnetlink /libnfnetlink/ /skeleton/
COPY --from=libnetfilter_conntrack /libnetfilter_conntrack/ /skeleton/
COPY --from=libnetfilter_cttimeout /libnetfilter_cttimeout/ /skeleton/
COPY --from=libnetfilter_cthelper /libnetfilter_cthelper/ /skeleton/
COPY --from=libnetfilter_queue /libnetfilter_queue/ /skeleton/
COPY --from=conntrack-tools /conntrack-tools/ /skeleton/

## sysctl(8) CLI from procps-ng (final image only, not container base)
COPY --from=procps-ng /procps-ng/ /skeleton/

## cryptsetup for encrypted partitions
COPY --from=cryptsetup /cryptsetup/ /skeleton/

## jsonc needed by libcryptsetup
COPY --from=jsonc /jsonc/ /skeleton/

# device-mapper from lvm2
COPY --from=lvm2-systemd /lvm2/ /skeleton/

COPY --from=multipath-tools /multipath-tools/ /skeleton/
## Use mount and cp to preserv symlinks, otherwise if we copy directly
## we will resolve the symlinks and copy the real files multiple times
## Copy libgcc_s.so.1 for multipathd deps
RUN --mount=from=gcc-stage0,src=/sysroot/usr/lib,dst=/mnt,ro mkdir -p /skeleton/usr/lib && cp -a /mnt/libgcc_s.so* /skeleton/usr/lib/

COPY --from=e2fsprogs /e2fsprogs/ /skeleton/

## mkfs.vfat, mkfs.fat and fsck.vfat. The busybox applet always makes FAT32
## and picks too few clusters on 4096-byte sectors, which UEFI then refuses.
COPY --from=dosfstools /dosfstools/ /skeleton/

## NFS client userspace. Required by Longhorn RWX and any other in-cluster
## NFS storage. The nfs-utils build stage trims its install to the
## client-only binaries we actually use, so the runtime deps reduce to
## libtirpc (mount.nfs) and libkeyutils (nfsidmap).
COPY --from=libtirpc /libtirpc/ /skeleton/

COPY --from=keyutils /keyutils/ /skeleton/

COPY --from=nfs-utils /nfs-utils/ /skeleton/

COPY --from=libucontext /libucontext/ /skeleton/

## systemd
COPY --from=systemd /systemd/ /skeleton/

## dbus
COPY --from=dbus-systemd /dbus/ /skeleton/

## seccomp
COPY --from=libseccomp /libseccomp/ /skeleton/

# copy pam but with systemd support
COPY --from=pam-systemd /pam/ /skeleton/

# libpwquality supplies pam_pwquality.so for CIS L1 5.4.1; cracklib is
# the FascistCheck backend libpwquality links against.
COPY --from=cracklib /cracklib/ /skeleton/
COPY --from=libpwquality /libpwquality/ /skeleton/

# copy shadow but with systemd support
COPY --from=shadow-systemd /shadow/ /skeleton/

# copy iscsi
COPY --from=openscsi /openscsi/ /skeleton/

# kmod needed by openscsi
COPY --from=kmod /kmod/ /skeleton/

# lzma needed by openscsi
COPY --from=xz /xz/ /skeleton/

COPY --from=tpm2-tss /tpm2-tss/ /skeleton/

COPY --from=libcap /libcap/ /skeleton/

COPY --from=audit /audit/ /skeleton/

## Real `less`, replacing the busybox applet — see kairos-io/kairos#3815.
## libtinfo and its terminfo entries come along because less links them;
## the ncurses-runtime stage strips the /usr/include headers that only
## exist on the ncurses builder for the less compile step.
COPY --from=ncurses-runtime / /skeleton/
COPY --from=less /less/ /skeleton/

COPY --from=extra-tools /tools/ /skeleton/

# Clean m4 leftover files if any, they are not used in runtime
RUN find /skeleton -type f -name '*.m4' -delete

# Strip binaries
RUN find /skeleton -type f ! -name 'fips.so' -print0 | xargs -0 scanelf --nobanner --osabi --etype "ET_DYN,ET_EXEC" --format "%F" | xargs -r strip --strip-unneeded


# Remove python artifacts
RUN find /skeleton -name "*.pyc" -delete
RUN find /skeleton -name "__pycache__" -type d -exec rm -rf {} +


FROM full-image-merge-base AS full-image-merge-no-fips
# Non-FIPS crypto for sshd is owned by kairos-init's
# /etc/ssh/sshd_config.d/05-kairos-hardening.conf. Hadron ships no crypto
# drop-in in non-FIPS builds.

FROM full-image-merge-base AS full-image-merge-fips
COPY --from=libkcapi /libkcapi/ /skeleton/
# FIPS crypto override. Sorts BEFORE kairos-init's 05-kairos-hardening.conf,
# so on FIPS builds this file's FIPS-validated Ciphers/MACs/KexAlgorithms/
# HostKeyAlgorithms win over kairos-init's post-quantum non-FIPS list.
COPY files/ssh/sshd_config.d/02-hadron-fips.conf /skeleton/etc/ssh/sshd_config.d/02-hadron-fips.conf


FROM full-image-merge-${FIPS} AS full-image-merge

## This target will assemble dracut and all its dependencies into the skeleton
FROM stage0files AS dracut-final
RUN apk add rsync pax-utils

## kmod for modprobe, insmod, lsmod, modinfo, rmmod. Draut depends on this
COPY --from=kmod /kmod/ /skeleton/

## fts library, dracut depends on this
COPY --from=fts /fts/ /skeleton/

## xz and liblzma, dracut depends on this
COPY --from=xz /xz/ /skeleton/

## lz4, dracut depends on this if mixed with systemd
COPY --from=lz4 /lz4/ /skeleton/

## gawk for dracut
COPY --from=gawk /gawk/ /skeleton/

## grub
COPY --from=grub-efi /grub-efi/ /skeleton/

COPY --from=grub-bios /grub-bios/ /skeleton/

COPY --from=shim /shim/ /skeleton/

## Dracut
COPY --from=dracut /dracut/ /skeleton/

# Strip binaries
# As this is added to the full-image-merge we still have to strip binaries here
RUN find /skeleton -type f ! -name 'fips.so' -print0 | xargs -0 scanelf --nobanner --osabi --etype "ET_DYN,ET_EXEC" --format "%F" | xargs -r strip --strip-unneeded


### Assemble the image depending on our bootloader
## either grub or systemd-boot for trusted boot
## To not merge things and have extra software where we dont want it we prepare a base image with all the
## needed software and then we merge it with the bootloader specific stuff

## This workarounds over the COPY not being able to run over the same dir
## We merge the base container + stage2-merge (kernel, sudo, systemd, etc) + dracut into a single dir
FROM alpine-base AS full-image-pre-grub
COPY --from=container / /skeleton
COPY --from=full-image-merge /skeleton /stage2-merge
RUN rsync -aHAX --keep-dirlinks  /stage2-merge/. /skeleton/
COPY --from=dracut-final /skeleton /dracut-final
RUN rsync -aHAX --keep-dirlinks  /dracut-final/. /skeleton/
# TODO: Remove the sd-boot efi files to save space

## We merge the base container + stage2-merge (kernel, sudo, systemd, etc) into a single dir
FROM alpine-base AS full-image-pre-systemd
COPY --from=container / /skeleton
COPY --from=full-image-merge /skeleton /stage2-merge
RUN rsync -aHAX --keep-dirlinks  /stage2-merge/. /skeleton/
# No dracut for systemd-boot

## Final image for grub
FROM scratch AS full-image-grub
COPY --from=full-image-pre-grub /skeleton /

## Final image for systemd-boot
FROM scratch AS full-image-systemd
COPY --from=full-image-pre-systemd /skeleton /

## Final image depending on the bootloader
# Used to split here, before systemctl preset-all: that step was unreliable
# under QEMU (SIGSEGV), so CI built this stage on x86, pushed it as an OCI
# image, and a native riscv64 runner imported it via buildx --build-context
# to run preset-all onward. Retested 2026-08-13 with qemu-user 10.2.2:
# preset-all completed on 21/21 emulated riscv64 runs (~0.9s each) and the
# whole `default` target built green under emulation — the QEMU failure that
# motivated the split (8855153, ca32df5) no longer reproduces on a current
# QEMU, so the split (and the native-runner dependency it existed for) is
# gone. Everything through preset-all now runs in one stage, on x86 like the
# rest of the pipeline.
FROM full-image-${BOOTLOADER} AS full-image-final
SHELL ["/bin/bash", "-c"]
ARG BUILD_ARCH
## Cleanup first
# We don't need headers
RUN rm -rf /RUN tree /skeleton usr/include
# Remove man files, 4,9Mb
RUN rm -rf /usr/share/man
RUN rm -rf /usr/local/share/man
# Remove docs 4,9Mb
RUN rm -rf /usr/share/doc
# remove info 3,8Mb
RUN rm -rf /usr/share/info
RUN rm -rf /usr/share/local/info
# remove locales to save space
RUN rm -rf /usr/share/locale
# Remove bash completions
RUN rm -rf /usr/share/bash-completion
RUN rm -rf /usr/local/share/bash-completion
# Remove gdb debug files
RUN rm -rf /usr/share/gdb/
RUN rm -rf /usr/local/share/gdb/
# Remove glib2 extra leftovers
RUN rm -rf /usr/local/share/glib-2.0
RUN rm -rf /usr/local/lib/glib-2.0/include/
RUN rm -rf /usr/local/share/gettext/its
# remove vmware translations
RUN rm -rf /usr/share/open-vm-tools/messages
# Remove cmake leftovers
RUN rm -rf /usr/lib/cmake/
# Remove zsh/fish completions
RUN rm -rf /usr/share/zsh
RUN rm -rf /usr/share/fish
# Remove useless keymaps
RUN rm -rf /usr/share/keymaps/amiga
RUN rm -rf /usr/share/keymaps/atari
RUN rm -rf /usr/share/keymaps/sun
# Remove static libs
RUN find / -name '*.a' -delete
RUN find / -name "*.la" -delete
RUN find / -name "*.pc" -delete
# Remove packageconfig files
RUN rm -Rf /usr/share/pkgconfig
## Small configs
# set a default locale
RUN echo "export LANG=en_US.UTF-8" >> /etc/profile.d/locale.sh
RUN echo "en_US.UTF-8" > /etc/locale.conf
RUN chmod 644 /etc/profile.d/locale.sh
RUN chmod 644 /etc/bash.bashrc
RUN busybox --install

# preset all systemd services (the QEMU crash that used to require running this
# natively no longer reproduces on qemu-user 10.2.2 — see the note above)
RUN systemctl preset-all
# Disable systemd-make-policy as we don't use it and it conflicts with
# measurements with PCR policies
# This is automatically brough in and creates a /var/lib/systemnd/pcrlock.json with measurements
# This conflicts with PCR policies that we want to enforce, as it tries to mix them
# This is new under 259 it seems, as before it would ignore the file and use the PCR policies instead
RUN systemctl disable systemd-pcrlock-make-policy && systemctl mask systemd-pcrlock-make-policy
# Add sysctl configs
# TODO: kernel tuning based on the environment? Hardening? better defaults?
COPY files/sysctl/* /etc/sysctl.d/
# Add modprobe configs (currently only the dirtyfrag mitigation, see the file
# for details). Remove the dirtyfrag.conf once the upstream kernel is patched.
COPY files/modprobe.d/* /etc/modprobe.d/
# copy a new login.defs to have better defaults as some stuff is already done by shadow and pam
COPY files/login.defs /etc/login.defs
# sshd hardening is owned by kairos-init's 05-kairos-hardening.conf.
# The only sshd drop-in hadron itself ships is 02-hadron-fips.conf, copied
# into FIPS builds by the full-image-merge-fips target above.
## Remove users stuff
RUN rm -f /etc/passwd /etc/shadow /etc/group /etc/gshadow
## Override root shell to /bin/bash (systemd basic.conf default is /bin/sh); /etc/sysusers.d/ wins over /usr/lib/sysusers.d/
COPY files/systemd/00-root.conf /etc/sysusers.d/00-root.conf
## Create any missing users from scratch
RUN systemd-sysusers
## Firmware layout. The blobs baked into the image live in the real directory
## /usr/lib/firmware, and /usr/lib/firmware/updates is a symlink to
## /usr/local/lib/firmware, which is where COS_PERSISTENT gets mounted.
##
## The kernel searches the override directory first. From fw_path[] in
## drivers/base/firmware_loader/main.c the order is firmware_class.path=,
## /lib/firmware/updates/$(uname -r), /lib/firmware/updates,
## /lib/firmware/$(uname -r), /lib/firmware, and a failed open moves to the
## next entry. So an operator blob placed on the persistent partition wins
## over the image one, with nothing on the kernel cmdline and nothing in the
## kernel config: /lib resolves through the /lib -> usr/lib skeleton symlink,
## and the loader reads through init's mount namespace, so it follows the
## symlink and sees sysext overlays.
##
## That precedence is per compression suffix, not absolute. The suffix retry
## wraps the fw_path[] walk instead of nesting inside it: _request_firmware
## calls fw_get_filesystem_firmware once with no suffix, then, only on
## -ENOENT, once with ".zst" and once with ".xz" (main.c:873-887 in the
## kernel this image builds, v7.1.8, identical to mainline), while the
## fw_path[] loop lives inside that function (main.c:513). Every path is
## tried uncompressed before any path is tried compressed. So an override
## only wins if its suffix comes no later than the image blob's in the
## sequence uncompressed, .zst, .xz. hadron-firmware runs upstream's
## copy-firmware.sh with --zstd, so the image blobs are .zst: an uncompressed
## or .zst override wins, and an .xz override silently loses to the image's
## .zst. Note the order is .zst before .xz.
##
## All of that presumes the loader was built with compression support, which
## is not universal here. CONFIG_FW_LOADER_COMPRESS_XZ and _ZSTD are set in
## default.config, default-arm64.config, cloud.config and cloud-arm64.config,
## but default-riscv64.config and cloud-riscv64.config both carry
## "# CONFIG_FW_LOADER_COMPRESS is not set" under CONFIG_FW_LOADER=y. On
## riscv64 only the uncompressed pass runs, so a .zst image blob does not
## load there at all and only an uncompressed override is ever read. Making
## riscv64 consume hadron-firmware's .zst output is a change to those two
## kernel configs, not to this layout.
##
## Degradation is safe both ways, and for two different reasons. With the
## persistent partition mounted but holding no firmware (a fresh install, and
## every boot after a state reset) the symlink dangles, the open yields
## -ENOENT, and the image blobs load. Before the partition is mounted (live
## media, initramfs) the symlink resolves to the empty
## /usr/local/lib/firmware that the RUN below creates, every lookup under it
## yields -ENOENT, and the image blobs load the same way. That mkdir is what
## makes the second case resolve rather than dangle, so it is not dead code.
## With the partition mounted and holding a blob, the override wins, subject
## to the suffix rule above.
##
## /usr/lib/firmware must stay a real directory: overlayfs merges a directory
## in an upper layer with a directory in a lower one, but an upper directory
## replaces a lower symlink outright. As a symlink it made a firmware sysext
## replace the baked-in blobs instead of adding to them.
##
## Two constraints follow for anything layered on this base, because
## /usr/lib/firmware/updates is now a symlink onto the persistent mount:
##
##   - A layer image must ship its blobs at usr/lib/firmware/<name> and must
##     not create usr/lib/firmware/updates/. buildkit resolves a COPY
##     destination through a symlink that already exists in the base, so a
##     COPY into that path writes to /usr/local/lib/firmware and the
##     COS_PERSISTENT mount hides it at runtime. That is the #4290 bug, for
##     one subtree.
##   - A sysext must not ship updates/ as a real directory either, by the
##     same overlayfs rule as above: an upper directory replaces the lower
##     symlink and the persistent override stops working with no error.
##
## hadron-firmware satisfies both today. Its targets are named after the top
## level folders of upstream linux-firmware, none of which is "updates", and
## kairos-io/hadron-firmware#31 moves its DESTDIR from
## /usr/local/lib/firmware to /usr/lib/firmware.
RUN mkdir -p /usr/lib/firmware /usr/local/lib/firmware && \
    ln -s /usr/local/lib/firmware /usr/lib/firmware/updates
## Symlink ld-musl-$ARCH.so to /bin/ldd to provide ldd functionality
RUN rm /bin/ldd
RUN if [ "${BUILD_ARCH}" == "aarch64" ]; then \
    ln -s /lib/ld-musl-aarch64.so.1 /bin/ldd; \
    elif [ "$BUILD_ARCH" == "riscv64" ]; then \
    ln -s /lib/ld-musl-riscv64.so.1 /bin/ldd; \
    else \
    ln -s /lib/ld-musl-x86_64.so.1 /bin/ldd; \
    fi
# Per-image component manifest (generated by the components-manifest stage).
# The four variants (fips/no-fips x grub/systemd) each get their own
# pre-generated file; ARG interpolation in COPY picks the right one.
ARG FIPS
ARG BOOTLOADER
COPY --from=components-manifest /gen/components/full-image-${FIPS}-${BOOTLOADER}.json /usr/lib/hadron/components.json
## Per-package post-install steps, the equivalent of a distro package's
## post-install hook: file modes, ownership and similar fixups that the
## upstream install does not do. One script per package under
## files/post-install/, run in name order on the final root filesystem, so
## nothing copied or merged later can undo them. The scripts are bind mounted
## and do not end up in the image.
RUN --mount=type=bind,source=files/post-install,target=/tmp/post-install \
    for script in /tmp/post-install/*.sh; do \
        echo "post-install: ${script##*/}" && bash -eu "$script" || exit 1; \
    done

## final image with debug
FROM full-image-final AS debug

COPY --from=strace /strace /
COPY --from=gdb-stage0 /gdb /
COPY --from=python-build /python /
RUN --mount=from=gcc-stage0,src=/sysroot/usr/lib,dst=/mnt,ro cp -a /mnt/libstdc++.so* /usr/lib/
CMD ["/bin/bash", "-l"]

## Final verification stage
FROM full-image-final AS image-test
COPY files/verify_binaries.sh /verify_binaries.sh
RUN chmod +x /verify_binaries.sh
RUN /verify_binaries.sh

### final image, last in case we call it without a target, it will build this one
FROM scratch AS default
COPY --from=full-image-final / /
CMD ["/bin/bash", "-l"]
