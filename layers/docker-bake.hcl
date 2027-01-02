# docker-bake.hcl: central build configuration for all Hadron layers.
#
# HADRON_VERSION is the single source of truth for the Hadron release every
# layer that ships no kernel module is built and tested against. It names both
# the hadron-toolchain image a layer is built from and the hadron base image its
# test stage runs on. The two images come from the same Hadron release and
# carry the same compiler, musl and libraries, so a layer built against one
# must be tested on the other. updatecli.d/toolchain.yaml moves it. The
# Dockerfiles still take it as two build arguments, HADRON_TOOLCHAIN_VERSION
# and HADRON_VERSION, which this file sets to the same value.
variable "HADRON_VERSION" {
  default = "v0.10.0"
}

# KERNELS is the list of kernels the kernel-module layers (KERNEL_LAYERS
# below) are built for, newest first, each with the Hadron release whose
# hadron-toolchain image ships it. It is not written here: kernels.yaml holds
# it, and scripts/kernels.rb turns that file into docker-bake.override.json,
# which bake reads on top of this file. CI does that before every bake, and a
# local build does it first:
#
#   cd layers
#   ruby scripts/kernels.rb override
#   docker buildx bake drbd
#
# Empty here, so without the override no kernel-module target exists.
variable "KERNELS" {
  default = []
}

# ZFS_LINUX_MAXIMUM is the newest kernel series the pinned OpenZFS release
# supports, the Linux-Maximum line of its META file. configure refuses a newer
# kernel. updatecli.d/zfs.yaml moves it together with ZFS_VERSION.
variable "ZFS_LINUX_MAXIMUM" {
  default = "7.3"
}

# KERNEL_LAYERS marks the layers that ship an out-of-tree kernel module, and
# is the one place a layer opts in. Each name maps to the range of kernels its
# pinned upstream version builds against, as a semver constraint. The layer is
# built once per kernel of KERNELS inside that range. A kernel outside it is
# skipped, and CI prints a warning for that pair instead of failing.
#
# To make a layer kernel-dependent, add it here and write its target like the
# drbd one: matrix over kernels_for(<layer>), labels merged with
# kernel_labels(k), tags from kernel_tags(<layer>, k). The workflows read this
# variable, so they need no change.
variable "KERNEL_LAYERS" {
  default = {
    drbd = "*"
    zfs  = "<= ${ZFS_LINUX_MAXIMUM}.x"
  }
}

# MODULE_SIGNING_CERT_FPR is the sha256 of the certificate of the key the
# kernel-module layers sign their modules with, lower case hex, and empty for
# unsigned modules. The key itself is the build secret module-signing-key:
#
#   key=../files/kernel/module-signing/ci-signing-key.pem
#   MODULE_SIGNING_CERT_FPR=$(sh ../files/kernel/module-signing/module-signing-key.sh fingerprint $key) \
#     docker buildx bake drbd --set "*.secrets=id=module-signing-key,src=$key"
#
# CI passes the release key on main and the public CI key on a pull request,
# see .github/workflows/layers.yml. Only a module signed with the key its
# kernel trusts loads under Secure Boot, and no released kernel trusts the CI
# key.
variable "MODULE_SIGNING_CERT_FPR" {
  default = ""
}

variable "REGISTRY" {
  default = "ghcr.io/kairos-io/hadron-layers"
}

variable "TAG" {
  default = "latest"
}

variable "REPO_URL" {
  default = "https://github.com/kairos-io/hadron"
}

# PLATFORMS is the set of target platforms every layer is built for. Override
# per-target with `--set <target>.platform=linux/amd64` when needed; bake's
# variable-override syntax doesn't support list-typed variables.
variable "PLATFORMS" {
  default = ["linux/amd64", "linux/arm64"]
}

# common_labels returns the OCI image labels shared by every layer. The
# per-layer title and description are merged in at the target level.
#
# `support` records who keeps the recipe working: `official` for a layer the
# Kairos maintainers maintain, which has a manifest in layers/updatecli.d so an
# upstream release reaches it and breakage blocks the build, and `community` for a
# contributed recipe carried on a best-effort basis. Both are built, tested and
# published by the same CI, so the vendor label stays Kairos either way; this
# label is about maintenance, not about who distributes the image.
#
# A target can add informational labels with merge(), the way zfs overrides
# base.name. None is required, and a missing one means "no claim":
#   io.kairos.hadron.layer.status         stable, beta or alpha (default stable)
#   io.kairos.hadron.layer.hadron-compat  semver range of Hadron, e.g. ">=0.6.1" (default *)
#   io.kairos.hadron.layer.kernel-compat  semver range of the kernel (default *)
# A kernel-module layer gets kernel-compat from kernel_labels() below, set to
# the exact kernel it was built for.
function "common_labels" {
  params = [title, description, support]
  result = {
    "org.opencontainers.image.title"       = title
    "org.opencontainers.image.description" = description
    "org.opencontainers.image.source"      = REPO_URL
    "org.opencontainers.image.url"         = REPO_URL
    "org.opencontainers.image.vendor"      = "Kairos"
    "org.opencontainers.image.base.name"   = "ghcr.io/kairos-io/hadron-toolchain:${HADRON_VERSION}"
    "io.kairos.hadron.layer.support"       = support
  }
}

# The entries of KERNELS that a kernel-module layer builds for: those inside
# the kernel range KERNEL_LAYERS gives it, newest first.
function "kernels_for" {
  params = [layer]
  result = [for k in KERNELS : k if semvercmp(k.version, KERNEL_LAYERS[layer])]
}

# Bake target name of one kernel build of a layer, drbd-k7-3-8 for kernel
# 7.3.8. A target name cannot hold a dot. `docker buildx bake drbd` builds
# every kernel of the layer, `docker buildx bake drbd-k7-3-8` one of them.
function "kernel_target" {
  params = [layer, k]
  result = "${layer}-k${replace(k.version, ".", "-")}"
}

# Labels of one kernel build. A module binds to the exact kernel it was built
# against (vermagic and symbol versions differ between patch releases), so
# kernel-compat names that exact kernel, not a series. base.name is the
# toolchain release of this kernel rather than HADRON_VERSION. module-signer
# is the certificate the modules are signed with (MODULE_SIGNING_CERT_FPR), or
# "none" for unsigned modules.
function "kernel_labels" {
  params = [k]
  result = {
    "org.opencontainers.image.base.name"    = "ghcr.io/kairos-io/hadron-toolchain:${k.hadron}"
    "io.kairos.hadron.layer.kernel-compat"  = k.version
    "io.kairos.hadron.layer.kernel-version" = k.version
    "io.kairos.hadron.layer.module-signer"  = MODULE_SIGNING_CERT_FPR != "" ? MODULE_SIGNING_CERT_FPR : "none"
  }
}

# Tags of one kernel build: <version>-k<kernel> for every kernel, and the plain
# <version> as well for the newest kernel the layer builds for, so a reference
# without the suffix keeps working. CI applies the same scheme to the software
# version it reads from the Dockerfile; TAG stands in for it here.
function "kernel_tags" {
  params = [layer, k]
  result = concat(
    ["${REGISTRY}/${layer}:${TAG}-k${k.version}"],
    k.version == kernels_for(layer)[0].version ? ["${REGISTRY}/${layer}:${TAG}"] : [],
  )
}

# A kernel-module layer with no kernel in its range has no target at all, and
# bake refuses a group that names a missing target, so only the layers with at
# least one kernel build are listed.
group "kernel_modules" {
  targets = [for layer, range in KERNEL_LAYERS : layer if length(kernels_for(layer)) > 0]
}

group "default" {
  targets = concat(
    ["git", "gpg", "fwupd", "tailscale", "htop", "smartmontools", "qemu-guest-agent", "containerd-shim-wasmtime", "containerd-shim-spin", "open-vm-tools"],
    [for layer, range in KERNEL_LAYERS : layer if length(kernels_for(layer)) > 0],
  )
}

target "git" {
  context    = "git"
  dockerfile = "Dockerfile"
  target     = "default"
  args = {
    HADRON_TOOLCHAIN_VERSION = HADRON_VERSION
    HADRON_VERSION           = HADRON_VERSION
  }
  labels    = common_labels("git", "Git version control system", "official")
  platforms = PLATFORMS
  tags      = ["${REGISTRY}/git:${TAG}"]
}

target "gpg" {
  context    = "gpg"
  dockerfile = "Dockerfile"
  target     = "default"
  args = {
    HADRON_TOOLCHAIN_VERSION = HADRON_VERSION
    HADRON_VERSION           = HADRON_VERSION
  }
  labels    = common_labels("gpg", "GnuPG and its runtime libraries", "official")
  platforms = PLATFORMS
  tags      = ["${REGISTRY}/gpg:${TAG}"]
}

target "fwupd" {
  context    = "fwupd"
  dockerfile = "Dockerfile"
  target     = "default"
  args = {
    HADRON_TOOLCHAIN_VERSION = HADRON_VERSION
    HADRON_VERSION           = HADRON_VERSION
  }
  labels    = common_labels("fwupd", "Firmware update daemon", "official")
  platforms = PLATFORMS
  tags      = ["${REGISTRY}/fwupd:${TAG}"]
}

# Built once per kernel of kernels_for("drbd"), see KERNEL_LAYERS. Each build
# is tested on the hadron base image of the same release as its toolchain, and
# its `test` stage boots that release's kernel and loads the module
# (scripts/kernel-load-test).
target "drbd" {
  name       = kernel_target("drbd", k)
  matrix     = { k = kernels_for("drbd") }
  context    = "drbd"
  dockerfile = "Dockerfile"
  target     = "default"
  contexts = {
    kernel-load-test = "scripts/kernel-load-test"
  }
  args = {
    HADRON_TOOLCHAIN_VERSION = k.hadron
    HADRON_VERSION           = k.hadron
    KERNEL_VERSION           = k.version
    MODULE_SIGNING_CERT_FPR  = MODULE_SIGNING_CERT_FPR
  }
  labels = merge(
    common_labels("drbd", "Out-of-tree DRBD 9 kernel module and drbd-utils", "official"),
    kernel_labels(k),
  )
  platforms = PLATFORMS
  tags      = kernel_tags("drbd", k)
}

# Built once per kernel of kernels_for("zfs"): the kernels of KERNELS that the
# pinned OpenZFS release supports (ZFS_LINUX_MAXIMUM). Each build is tested on
# the hadron base image of the same release as its toolchain.
target "zfs" {
  name       = kernel_target("zfs", k)
  matrix     = { k = kernels_for("zfs") }
  context    = "zfs"
  dockerfile = "Dockerfile"
  target     = "default"
  contexts = {
    kernel-load-test = "scripts/kernel-load-test"
  }
  args = {
    HADRON_TOOLCHAIN_VERSION = k.hadron
    HADRON_VERSION           = k.hadron
    KERNEL_VERSION           = k.version
    MODULE_SIGNING_CERT_FPR  = MODULE_SIGNING_CERT_FPR
  }
  labels = merge(
    common_labels("zfs", "OpenZFS kernel module and userspace tools", "official"),
    kernel_labels(k),
  )
  platforms = PLATFORMS
  tags      = kernel_tags("zfs", k)
}

target "htop" {
  context    = "htop"
  dockerfile = "Dockerfile"
  target     = "default"
  args = {
    HADRON_TOOLCHAIN_VERSION = HADRON_VERSION
    HADRON_VERSION           = HADRON_VERSION
  }
  labels    = common_labels("htop", "Interactive process viewer", "official")
  platforms = PLATFORMS
  tags      = ["${REGISTRY}/htop:${TAG}"]
}

target "smartmontools" {
  context    = "smartmontools"
  dockerfile = "Dockerfile"
  target     = "default"
  args = {
    HADRON_TOOLCHAIN_VERSION = HADRON_VERSION
    HADRON_VERSION           = HADRON_VERSION
  }
  labels    = common_labels("smartmontools", "Disk health tools: smartctl and the smartd daemon", "official")
  platforms = PLATFORMS
  tags      = ["${REGISTRY}/smartmontools:${TAG}"]
}

target "qemu-guest-agent" {
  context    = "qemu-guest-agent"
  dockerfile = "Dockerfile"
  target     = "default"
  args = {
    HADRON_TOOLCHAIN_VERSION = HADRON_VERSION
    HADRON_VERSION           = HADRON_VERSION
  }
  labels    = common_labels("qemu-guest-agent", "QEMU guest agent (qemu-ga) for virtual machines", "official")
  platforms = PLATFORMS
  tags      = ["${REGISTRY}/qemu-guest-agent:${TAG}"]
}

# Tailscale builds from the upstream golang image rather than the toolchain
# (see tailscale/Dockerfile), so it takes no HADRON_TOOLCHAIN_VERSION.
target "tailscale" {
  context    = "tailscale"
  dockerfile = "Dockerfile"
  target     = "default"
  args = {
    HADRON_VERSION = HADRON_VERSION
  }
  # Spelled out rather than using common_labels(): that helper hardcodes
  # org.opencontainers.image.base.name to the toolchain image, which this
  # layer is not built from.
  #
  # The golang tag below is the only version in this file that is not a
  # variable, so it is also the only one that can fall behind the Dockerfile it
  # describes. It must stay equal to the builder FROM in tailscale/Dockerfile.
  # updatecli.d/golang.yaml moves both in one pull request, and
  # tests/layers_policy_test.rb fails the build if they ever differ.
  labels = {
    "org.opencontainers.image.title"       = "tailscale"
    "org.opencontainers.image.description" = "Tailscale node agent (tailscaled) and CLI"
    "org.opencontainers.image.source"      = REPO_URL
    "org.opencontainers.image.url"         = REPO_URL
    "org.opencontainers.image.vendor"      = "Kairos"
    "org.opencontainers.image.base.name"   = "docker.io/library/golang:1.27.5-alpine"
    "io.kairos.hadron.layer.support"       = "official"
  }
  platforms = PLATFORMS
  tags      = ["${REGISTRY}/tailscale:${TAG}"]
}

target "containerd-shim-wasmtime" {
  context    = "containerd-shim-wasmtime"
  dockerfile = "Dockerfile"
  target     = "default"
  args = {
    HADRON_TOOLCHAIN_VERSION = HADRON_VERSION
    HADRON_VERSION           = HADRON_VERSION
  }
  labels    = common_labels("containerd-shim-wasmtime", "containerd shim for WebAssembly workloads on wasmtime (runwasi)", "official")
  platforms = PLATFORMS
  tags      = ["${REGISTRY}/containerd-shim-wasmtime:${TAG}"]
}

target "containerd-shim-spin" {
  context    = "containerd-shim-spin"
  dockerfile = "Dockerfile"
  target     = "default"
  args = {
    HADRON_TOOLCHAIN_VERSION = HADRON_VERSION
    HADRON_VERSION           = HADRON_VERSION
  }
  labels    = common_labels("containerd-shim-spin", "containerd shim for Spin WebAssembly applications", "official")
  platforms = PLATFORMS
  tags      = ["${REGISTRY}/containerd-shim-spin:${TAG}"]
}

# Its versions are the ones Hadron pins for its own cloud images, and
# updatecli.d/open-vm-tools.yaml moves them only once the hadron-sources cache
# carries them. It stays beta until it has run in a real VMware guest: CI is not
# one, so the test stage cannot reach the hypervisor.
target "open-vm-tools" {
  context    = "open-vm-tools"
  dockerfile = "Dockerfile"
  target     = "default"
  args = {
    HADRON_TOOLCHAIN_VERSION = HADRON_VERSION
    HADRON_VERSION           = HADRON_VERSION
  }
  labels = merge(
    common_labels("open-vm-tools", "VMware guest tools (vmtoolsd) for virtual machines", "official"),
    {
      "io.kairos.hadron.layer.status" = "beta"
    },
  )
  platforms = PLATFORMS
  tags      = ["${REGISTRY}/open-vm-tools:${TAG}"]
}
