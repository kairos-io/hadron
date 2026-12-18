# HADRON_TOOLCHAIN_VERSION is provided centrally via docker-bake.hcl.
ARG HADRON_TOOLCHAIN_VERSION
ARG HADRON_VERSION

FROM ghcr.io/kairos-io/hadron-toolchain:${HADRON_TOOLCHAIN_VERSION} AS downloader
RUN mkdir -p /output

WORKDIR /sources

ARG GNUPG_VERSION=2.5.24
RUN curl -L https://gnupg.org/ftp/gcrypt/gnupg/gnupg-${GNUPG_VERSION}.tar.bz2 -o gnupg.tar.bz2

ARG LIBGPG_ERROR_VERSION=1.62
RUN curl -L https://gnupg.org/ftp/gcrypt/gpgrt/libgpg-error-${LIBGPG_ERROR_VERSION}.tar.bz2 -o libgpg-error.tar.bz2

ARG LIBGCRYPT_VERSION=1.12.5
RUN curl -L https://gnupg.org/ftp/gcrypt/libgcrypt/libgcrypt-${LIBGCRYPT_VERSION}.tar.bz2 -o libgcrypt.tar.bz2

ARG LIBASSUAN_VERSION=3.0.2
RUN curl -L https://gnupg.org/ftp/gcrypt/libassuan/libassuan-${LIBASSUAN_VERSION}.tar.bz2 -o libassuan.tar.bz2

ARG LIBKSBA_VERSION=1.9.2
RUN curl -L https://gnupg.org/ftp/gcrypt/libksba/libksba-${LIBKSBA_VERSION}.tar.bz2 -o libksba.tar.bz2

ARG NPTH_VERSION=1.8
RUN curl -L https://gnupg.org/ftp/gcrypt/npth/npth-${NPTH_VERSION}.tar.bz2 -o npth.tar.bz2

RUN tar -xf gnupg.tar.bz2 && mv gnupg-* gnupg
RUN tar -xf libgpg-error.tar.bz2 && mv libgpg-error-* libgpg-error
RUN tar -xf libgcrypt.tar.bz2 && mv libgcrypt-* libgcrypt
RUN tar -xf libassuan.tar.bz2 && mv libassuan-* libassuan
RUN tar -xf libksba.tar.bz2 && mv libksba-* libksba
RUN tar -xf npth.tar.bz2 && mv npth-* npth


FROM downloader AS libgpg-error
WORKDIR /sources/libgpg-error
RUN ./configure ${COMMON_CONFIGURE_ARGS} --disable-dependency-tracking --disable-doc --disable-tests \
    --disable-shared --enable-static
RUN make -s -j${JOBS} && make -s -j${JOBS} install DESTDIR=/output


FROM downloader AS libgcrypt
COPY --from=libgpg-error /output/ /
WORKDIR /sources/libgcrypt
RUN ./configure ${COMMON_CONFIGURE_ARGS} --disable-dependency-tracking --disable-doc --disable-tests \
    --disable-shared --enable-static
RUN make -s -j${JOBS}
RUN make -s -j${JOBS} install DESTDIR=/output

FROM downloader AS libassuan
COPY --from=libgpg-error /output/ /
WORKDIR /sources/libassuan
RUN ./configure ${COMMON_CONFIGURE_ARGS} --disable-dependency-tracking --disable-doc --disable-tests \
    --disable-shared --enable-static
RUN make -s -j${JOBS}
RUN make -s -j${JOBS} install DESTDIR=/output

FROM downloader AS libksba
COPY --from=libgpg-error /output/ /
WORKDIR /sources/libksba
RUN ./configure ${COMMON_CONFIGURE_ARGS} --disable-dependency-tracking --disable-doc --disable-tests \
    --disable-shared --enable-static
RUN make -s -j${JOBS}
RUN make -s -j${JOBS} install DESTDIR=/output

FROM downloader AS npth
COPY --from=libgpg-error /output/ /
WORKDIR /sources/npth
RUN ./configure ${COMMON_CONFIGURE_ARGS} --disable-dependency-tracking --disable-doc --disable-tests \
    --disable-shared --enable-static
RUN make -s -j${JOBS}
RUN make -s -j${JOBS} install DESTDIR=/output

# gpg required to verify the signatures
FROM downloader AS gpg
COPY --from=libgpg-error /output/ /
COPY --from=libgcrypt /output/ /
COPY --from=libksba /output/ /
COPY --from=libassuan /output/ /
COPY --from=npth /output/ /
WORKDIR /sources/gnupg
# remove --quiet flag from configure args
ENV COMMON_CONFIGURE_ARGS="${COMMON_CONFIGURE_ARGS//--quiet/}"
RUN ./configure ${COMMON_CONFIGURE_ARGS} --disable-dependency-tracking --disable-doc \
    --disable-gpgsm --disable-scdaemon --disable-dirmngr --disable-keyboxd --disable-tpm2d --disable-gpgtar \
    --disable-tofu --disable-libdns --disable-photo-viewers --disable-card-support --disable-ccid-driver --disable-ntbtls \
    --disable-ldap --disable-nls --disable-tests --disable-wks-tools
RUN make -s -j${JOBS}
RUN make -s -j${JOBS} install DESTDIR=/output


# Merge all built outputs and strip dev artifacts (headers, static libs, pkgconfig,
# man pages). The helper libraries are linked statically into the gpg binaries,
# so the final layer ships no shared copies that would replace the host ones.
FROM downloader AS merge
COPY --from=libgpg-error /output/ /output/
COPY --from=libgcrypt /output/ /output/
COPY --from=libksba /output/ /output/
COPY --from=libassuan /output/ /output/
COPY --from=npth /output/ /output/
COPY --from=gpg /output/ /output/
RUN find /output -name "*.h"  -delete && \
    find /output -name "*.a"  -delete && \
    find /output -name "*.la" -delete && \
    find /output -name "*.pc" -delete && \
    rm -rf /output/usr/include \
           /output/usr/share/man \
           /output/usr/share/doc \
           /output/usr/share/info \
           /output/usr/share/aclocal \
           /output/usr/share/common-lisp

# Final layer: only the built gpg binaries and their runtime dependencies.
# Use as a layer on top of Hadron:
#   FROM ghcr.io/kairos-io/hadron:VERSION
#   COPY --from=ghcr.io/kairos-io/gpg:TAG / /
# Or create a sysextension with the help of Auroraboot (https://github.com/kairos-io/auroraboot)
FROM scratch AS default
COPY --from=merge /output/ /

# Smoke-test the built layer against a Hadron base image. Any RUN failure
# here fails the build and gates the release step in CI. Runs an offline
# sign/verify roundtrip with an ephemeral keypair to exercise libgcrypt,
# libgpg-error, libassuan and libksba in one shot.
# HADRON_VERSION is pinned centrally in docker-bake.hcl and bumped by
# Renovate when a newer semver tag is published to GHCR.
FROM ghcr.io/kairos-io/hadron:${HADRON_VERSION} AS test
COPY --from=default / /
RUN gpg --version
RUN gpgv --version
# The layer must not ship the helper libraries as shared objects, and no
# binary in it may load them from the host either.
RUN set -eu; \
    helpers='libgpg-error|libgcrypt|libassuan|libksba|libnpth|libsqlite3'; \
    if find / -xdev \( -path /proc -o -path /sys \) -prune -o -name '*.so*' -print | grep -E "/($helpers)\.so"; then \
        echo "layer ships shared helper libraries"; exit 1; \
    fi; \
    for f in /usr/bin/* /usr/sbin/* /usr/libexec/*; do \
        [ -f "$f" ] || continue; \
        if ldd "$f" 2>&1 | grep -E "$helpers"; then \
            echo "$f links a shared helper library"; exit 1; \
        fi; \
    done
RUN set -eux; \
    export GNUPGHOME=$(mktemp -d); \
    gpg --batch --pinentry-mode loopback --passphrase '' \
        --quick-gen-key 'Hadron Test <test@hadron.local>' rsa2048 default 1y; \
    gpg --list-keys | grep -q test@hadron.local; \
    echo "hadron layer smoke test" > /tmp/msg; \
    gpg --batch --pinentry-mode loopback --passphrase '' --sign /tmp/msg; \
    gpg --verify /tmp/msg.gpg; \
    rm -rf "$GNUPGHOME" /tmp/msg /tmp/msg.gpg
