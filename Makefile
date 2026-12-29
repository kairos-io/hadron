# The tag `build-hadron` writes and `build-kairos` reads. It is deliberately a
# local-only tag: when this named a published registry reference, an
# out-of-band `docker pull ghcr.io/kairos-io/hadron:main` -- by any other
# script, tool or human on the box -- silently replaced the base that
# `build-hadron` had just produced, and the next `build-kairos` layered
# kairos-init onto the published image instead of the local one. That reads as
# "my change was reverted during the kairos build" and costs an hour of rebuild
# to not diagnose. CI never hit it because it tags per commit SHA.
#
# What this does NOT close, so nobody rules it out when the symptom comes back:
#   - `pull-image` retags PULL_IMAGE_NAME onto IMAGE_NAME on purpose, so `make
#     build` after `make build-hadron` still replaces the local base. Use `make
#     build-scratch` to keep it.
#   - This is one tag in one docker daemon, so a second checkout on the same
#     box overwrites the first one's base. Pass IMAGE_NAME per checkout if you
#     need them isolated.
IMAGE_NAME ?= hadron:local
# The published base `pull-image` fetches, retagged to IMAGE_NAME so that
# `make build` and `make build-scratch` feed build-kairos the same way. The
# name follows the images CI publishes: hadron[-cloud][-fips][-trusted], from
# KERNEL_TYPE, FIPS and BOOTLOADER. Recursive on purpose, so it reads those
# three after the whole Makefile and the command line have set them.
PULL_IMAGE_NAME ?= ghcr.io/kairos-io/hadron$(if $(filter cloud,$(KERNEL_TYPE)),-cloud)$(if $(filter fips,$(FIPS)),-fips)$(if $(filter systemd,$(BOOTLOADER)),-trusted):main
INIT_IMAGE_NAME ?= hadron-init
AURORA_IMAGE ?= quay.io/kairos/auroraboot:v4.9.3
TARGET ?= default
JOBS ?= $(shell nproc)
## Optional load cap forwarded to make -l inside the build. Empty means no cap.
MAX_LOAD ?=
HADRON_VERSION ?= $(shell git describe --tags --always --dirty)
VERSION ?= v0.0.0
BOOTLOADER ?= grub
KERNEL_TYPE ?= default
KEYS_DIR ?= ${PWD}/tests/assets/keys
## A PEM file with the kernel module signing key and its certificate. Empty
## signs the modules with the public CI key in files/kernel/module-signing/,
## which is fine for a local build and wrong for a release. See the README there.
MODULE_SIGNING_KEY ?=
comma := ,
MODULE_SIGNING_ARGS = $(if $(MODULE_SIGNING_KEY),--secret id=module-signing-key$(comma)src=$(abspath $(MODULE_SIGNING_KEY)) --build-arg MODULE_SIGNING_CERT_FPR=$$(sh files/kernel/module-signing/module-signing-key.sh check $(MODULE_SIGNING_KEY)))
CURRENT_DIR := $(dir $(lastword $(MAKEFILE_LIST)))
PROGRESS ?= none
PROGRESS_FLAG = --progress=${PROGRESS}
KUBERNETES_DISTRO ?=
KUBERNETES_VERSION ?= latest
FIPS ?= "no-fips"
# Pinned commit, not a branch: build-kairos fetches this file live at build
# time, so leaving it on `master` means every hadron CI run depends on
# whatever kairos/master happens to be at the moment it runs, not on
# hadron's own diff. PR #564's CI went red on `reset tests` on 2026-08-13
# from exactly this: kairos/master's ARG KAIROS_INIT moved between two
# otherwise-identical PR runs on this repo, with zero hadron code change
# in between. Bump deliberately, and only to a commit where kairos's own
# CI (github.com/kairos-io/kairos/actions) is green — this SHA is the
# commit before kairos merged 'feat/monorepo-kairos-init', whose Unit
# tests job is currently red on a broken //go:embed pattern. Override
# with `make build-kairos KAIROS_DOCKERFILE_REF=master` to test against
# tip.
KAIROS_DOCKERFILE_REF ?= c2426c11c34198fcb50bfe4d43e827619292e26f
# Versions live in the committed Dockerfile as `ARG <NAME>_VERSION=<v>`
# defaults (single source of truth); grep them out here so the Makefile
# does not carry a duplicate value.
KERNEL_VERSION ?= $(shell awk -F= '/^ARG KERNEL_VERSION=/{print $$2; exit}' Dockerfile)
DWARVES_VERSION ?= $(shell awk -F= '/^ARG DWARVES_VERSION=/{print $$2; exit}' Dockerfile)
# Major of GCC_VERSION, for the toolchain update-kernel-configs resolves with.
KERNEL_CONFIG_GCC ?= $(shell awk -F= '/^ARG GCC_VERSION=/{split($$2, v, "."); print v[1]; exit}' Dockerfile)
KERNEL_CONFIG_IMAGE ?= debian:forky
KERNEL_CONFIG_PACKAGES ?= make perl bc flex bison wget xz-utils ca-certificates libc6-dev \
	binutils gcc-$(KERNEL_CONFIG_GCC) gcc-$(KERNEL_CONFIG_GCC)-plugin-dev \
	binutils-aarch64-linux-gnu gcc-$(KERNEL_CONFIG_GCC)-aarch64-linux-gnu \
	gcc-$(KERNEL_CONFIG_GCC)-plugin-dev-aarch64-linux-gnu libc6-dev-arm64-cross \
	binutils-riscv64-linux-gnu gcc-$(KERNEL_CONFIG_GCC)-riscv64-linux-gnu \
	gcc-$(KERNEL_CONFIG_GCC)-plugin-dev-riscv64-linux-gnu libc6-dev-riscv64-cross
# Docker architecture settings + build defaults derived from this
ARCH ?= amd64
# Build architecture settings
TARGET_ARCH = x86-64
BUILD_ARCH = x86_64
MODEL ?= generic



# Adjust ARCH variable to match Docker platform naming conventions
# in case we pass x86_64 or aarch64 we set the proper values
ifeq ($(ARCH),aarch64)
	ARCH := arm64
	TARGET_ARCH := aarch64
	BUILD_ARCH := aarch64
else ifeq ($(ARCH),arm64)
	TARGET_ARCH := aarch64
	BUILD_ARCH := aarch64
else ifeq ($(ARCH),amd64)
	# do nothing
else ifeq ($(ARCH),riscv64)
	TARGET_ARCH := riscv64
	BUILD_ARCH := riscv64
# Exit if invalid arch
else
$(error "Architecture $(ARCH) is not supported. Please use 'amd64', 'arm64', or 'riscv64'.")
endif

# The riscv64 kernel configs cannot enable CONFIG_CRYPTO_FIPS, so a FIPS
# image for riscv64 would ship without kernel FIPS mode.
ifeq ($(ARCH)$(filter fips,$(FIPS)),riscv64fips)
$(error "FIPS=fips is not supported on riscv64. Please use FIPS=no-fips or ARCH=amd64/arm64.")
endif

# Adjust the local image name based on BOOTLOADER.
# If we are building with systemd (Trusted Boot), we switch to the trusted
# variant of the local Hadron image. If the user has overridden the name, we
# respect that. PULL_IMAGE_NAME picks its variant above.
# If we are building with grub, we do nothing.
ifeq ($(BOOTLOADER),systemd)
	ifeq ($(IMAGE_NAME),hadron:local)
          IMAGE_NAME := hadron-trusted:local
	endif
endif

# Check fi bootloader is grub or systemd
ifeq ($(BOOTLOADER),grub)
	# No change needed
else ifeq ($(BOOTLOADER),systemd)
	# No change needed
else
$(error "Invalid BOOTLOADER value: $(BOOTLOADER). Must be 'grub' or 'systemd'.")
endif


.DEFAULT_GOAL := help

.PHONY: targets
targets:
	@echo "Usage: make <target> <variable>=<value>"
	@echo "For example: make build BOOTLOADER=grub VERSION=v0.0.0"
	@echo "Available targets:"
	@echo "------------------------------------------------------------------------"
	@echo "build: Build the Hadron+Kairos OCI images and the ISO image"
	@echo "build-hadron: Build the Hadron OCI image"
	@echo "build-kairos: Build the Hadron+Kairos OCI images"
	@echo "build-iso: Build the GRUB or Trusted Boot ISO image based on the BOOTLOADER variable. Expects the Hadron+Kairos OCI images to be built already."
	@echo "grub-iso: Build the GRUB ISO image. Expects the Hadron+Kairos OCI images to be built already."
	@echo "trusted-iso: Build the Trusted Boot ISO image. Expects the Hadron+Kairos OCI images to be built already."
	@echo "components: Generate components.json + components.md for the working tree"
	@echo "test-components: Run the component-generator shell test"
	@echo "test-image-inputs: Verify the path gate's skip list against the Dockerfile and PR_multiarch.yml"
	@echo "test-layers-changed: Verify the check that tells layers.yml whether a pull request touches the layers"
	@echo "test-source-checksums: Verify the sources.yaml checksum refresher the autobumper runs"
	@echo "test-patch-headers: Verify every patch under patches/ carries a header"
	@echo "test-make-helpers: Verify make help, run-qemu's ISO pick, and that bump-deps is gone"
	@echo "run-qemu: Boot the newest build/kairos-hadron-*.iso in QEMU. Set ISO_FILE to boot another one."

.PHONY: help
help: targets
	@echo "------------------------------------------------------------------------"
	@echo "The BOOTLOADER variable can be set to 'grub' or 'systemd'. The default is 'grub'. Set 'systemd' to build a Trusted Boot image."
	@echo "The KERNEL_TYPE variable can be set to 'default' or 'cloud'. The default is 'default'."
	@echo "The FIPS variable can be set to 'fips' to build with FIPS support, or 'no-fips' to build without FIPS support. The default is 'no-fips'. FIPS is not available on riscv64."
	@echo "The ARCH variable can be set to 'amd64', 'arm64', or 'riscv64'. The default is 'amd64'. It will build for x86-64, aarch64, or riscv64 respectively."
	@echo "The VERSION variable can be set to the version of the generated kairos+hadrond image. The default is v0.0.0."
	@echo "The IMAGE_NAME variable can be set to the local tag of the Hadron image that is built and that build-kairos uses as its base. The default is 'hadron:local' ('hadron-trusted:local' with BOOTLOADER=systemd)."
	@echo "The PULL_IMAGE_NAME variable can be set to the published Hadron image that pull-image fetches. The default is 'ghcr.io/kairos-io/hadron:main', with '-cloud' for KERNEL_TYPE=cloud, '-fips' for FIPS=fips and '-trusted' for BOOTLOADER=systemd added to the image name (for example 'ghcr.io/kairos-io/hadron-cloud-fips-trusted:main')."
	@echo "The INIT_IMAGE_NAME variable can be set to the name of the Kairos image builts from Hadron. The default is 'hadron-init'."
	@echo "The KUBERNETES_DISTRO variable can be set to a Kubernetes distribution (e.g., 'k3s') to build a standard image. If not set, a core image will be built."
	@echo "The MODULE_SIGNING_KEY variable can be set to a PEM file with the kernel module signing key and its certificate. The default signs the modules with the public CI key in files/kernel/module-signing/, which must not be used for a release."
	@echo "The KEYS_DIR variable can be set to the directory containing the keys for the Trusted Boot image. The default is to use the keys that we use for testing, which are INSECURE and should not be used in production."
	@echo "update-kernel-configs: Run 'make olddefconfig' against the current KERNEL_VERSION for all six x86_64, arm64, and riscv64 configs and update them in place. Run this after bumping KERNEL_VERSION."
	@echo "------------------------------------------------------------------------"
	@echo "The expected keys in the KEYS_DIR are:"
	@echo " - tpm2-pcr-private.pem: The private key for the TPM2 measurements used for the Trusted Boot image"
	@echo " - db.key: The private key to sign the EFI files"
	@echo " - db.pem: The certificate to sign the EFI files"
	@echo " - db.auth, KEK.auth, PK.auth: The public authentication keys to inject into the EFI firmware"


.PHONY: build-scratch
build-scratch: build-hadron build-kairos build-iso

.PHONY: build
build: pull-image build-kairos build-iso

pull-image:
	@echo "Pulling base Hadron image from ${PULL_IMAGE_NAME}..."
	@docker pull --platform=${ARCH} ${PULL_IMAGE_NAME}
	@docker tag ${PULL_IMAGE_NAME} ${IMAGE_NAME}

.PHONY: test-render
test-render: ## Verify cache and fork source rendering, and the make -l flags
	@./tests/render-fork-sources.sh
	@./tests/render-make-flags.sh

.PHONY: test-image-tags
test-image-tags: ## Verify build-hadron and build-kairos agree on a local-only base tag
	@./tests/make-image-tags.sh

.PHONY: test-kernel-config-toolchain
test-kernel-config-toolchain: ## Verify update-kernel-configs resolves with a toolchain as new as the build, cross for arm64 and riscv64
	@./tests/kernel-config-cross-compile.sh

.PHONY: test-kernel-config-normalize
test-kernel-config-normalize: ## Verify the kernel config normalizer drops toolchain noise and keeps every setting
	@sh ./tests/kernel-config-normalize_test.sh

.PHONY: test-source-probe
test-source-probe: ## Verify the source-cache probe retries a stalled connection
	@./tests/list-missing-sources-retry.sh

.PHONY: test-workflow-gates
test-workflow-gates: ## Verify every pull_request job that logs into quay excludes forks and dependabot
	@./tests/workflow-secret-gates.sh
	@sh ./tests/workflow-secret-gates_test.sh

.PHONY: test-rulesets
test-rulesets: ## Verify the ruleset files require code owner review and a fresh approval after each push
	@./tests/rulesets.sh

.PHONY: test-image-inputs
test-image-inputs: ## Verify the path gate's skip list against the Dockerfile and PR_multiarch.yml
	@sh ./tests/image-inputs_test.sh

.PHONY: test-layers-changed
test-layers-changed: ## Verify the check that tells layers.yml whether a pull request touches the layers
	@sh ./tests/layers-changed_test.sh

.PHONY: test-source-checksums
test-source-checksums: ## Verify the sources.yaml checksum refresher the autobumper runs
	@sh ./hack/refresh-source-checksums_test.sh

.PHONY: test-version-downgrades
test-version-downgrades: ## Verify the autobumper never moves a version backwards
	@sh ./tests/revert-version-downgrades_test.sh

.PHONY: test-bump-pr-action
test-bump-pr-action: ## Verify what the autobumper does with an existing bump pull request
	@sh ./tests/bump-pr-action_test.sh

.PHONY: test-updatecli-log
test-updatecli-log: ## Verify the autobumper fails when updatecli reports a source error
	@sh ./tests/updatecli-check-log_test.sh

.PHONY: test-autobumper-changelog
test-autobumper-changelog: ## Verify the release-notes excerpt in bump pull requests pings no one
	@ruby ./tests/autobumper-changelog_test.rb

.PHONY: test-release-notes
test-release-notes: ## Verify a re-run of the release-notes job keeps one components section
	@sh ./tests/release-notes-body_test.sh

.PHONY: test-dockerfile-check-errors
test-dockerfile-check-errors: ## Verify the Dockerfile check tells an unpublished source from a real error
	@sh ./.github/scripts/dockerfile-check-errors_test.sh

.PHONY: test-bash-patch-level
test-bash-patch-level: ## Verify the autobumper's bash patch level source
	@sh ./tests/bash-patch-level_test.sh

.PHONY: test-image-size
test-image-size: ## Verify the size report measures pulled and loaded images the same way
	@sh ./tests/size-rootfs-bytes.sh

.PHONY: test-copy-context
test-copy-context: ## Verify every Dockerfile COPY source survives .dockerignore
	@./tests/dockerfile-copy-context.sh

.PHONY: test-make-helpers
test-make-helpers: ## Verify make help, run-qemu's ISO pick, and that bump-deps is gone
	@./tests/make-helpers.sh

.PHONY: test-updatecli-sources
test-updatecli-sources: ## Verify every updatecli shell source fails when it finds no version
	@./tests/updatecli-empty-source.sh

.PHONY: test-patch-headers
test-patch-headers: ## Verify every patch under patches/ carries a header
	@sh ./hack/check-patch-headers_test.sh

.PHONY: test-module-signing
test-module-signing: ## Verify the module signing key selection and the kernel and module signer check
	@sh ./tests/module-signing-key_test.sh

.PHONY: test-cache-tag-cleanup
test-cache-tag-cleanup: ## Verify the PR cache cleanup never deletes a manifest a kept tag shares
	@bash ./.github/scripts/delete-cache-tags_test.sh

.PHONY: test-source-provenance
test-source-provenance: ## Verify the release provenance lists every source tarball the build pulled
	@sh ./tests/source-provenance_test.sh

## Component manifests for the working tree, written to gen/components/.
## The build does NOT need this: the Dockerfile's components-manifest stage
## generates the same files inside the build, so `docker build .` works on a
## fresh clone. Kept for inspecting what a variant would ship without running
## a build. Nothing under gen/ is committed.
## The stage lists live in hack/gen-manifests.sh, which runs with `set -eu`
## so a failure part-way through the five manifests stops the target instead of
## leaving a partial set behind.
.PHONY: gen-components
gen-components:
	@sh hack/gen-manifests.sh --format flat --out-dir gen/components --quiet

## This builds the Hadron image from scratch
build-hadron:
	@echo "Building Hadron image..."
	@docker build ${PROGRESS_FLAG} --platform=${ARCH} --load \
	--build-arg JOBS=${JOBS} \
	--build-arg MAX_LOAD=${MAX_LOAD} \
	--build-arg ARCH=${TARGET_ARCH} \
	--build-arg BUILD_ARCH=${BUILD_ARCH} \
	--build-arg VERSION=${HADRON_VERSION} \
	--build-arg BOOTLOADER=${BOOTLOADER} \
	--build-arg KERNEL_TYPE=${KERNEL_TYPE} \
	--build-arg FIPS=${FIPS} \
	$(MODULE_SIGNING_ARGS) \
	-t ${IMAGE_NAME} \
	--target ${TARGET} .
	@echo "Hadron image built successfully"

## This builds the Kairos image based off Hadron
build-kairos:
	@echo "Building Kairos image..."
	@echo "Fetching Dockerfile from kairos repository..."
	@mkdir -p build
	@curl -sSL https://raw.githubusercontent.com/kairos-io/kairos/${KAIROS_DOCKERFILE_REF}/images/Dockerfile -o build/Dockerfile.kairos || (echo "Error: Failed to fetch Dockerfile from kairos repository" && exit 1)
	@if [ "${BOOTLOADER}" = "systemd" ]; then \
  		TRUSTED_BOOT="true"; \
	else \
		TRUSTED_BOOT="false"; \
	fi; \
	if [ -n "${KUBERNETES_DISTRO}" ]; then \
		echo "Building standard image with Kubernetes distribution: ${KUBERNETES_DISTRO}, version: ${KUBERNETES_VERSION}"; \
		KUBERNETES_ARGS="--build-arg KUBERNETES_DISTRO=${KUBERNETES_DISTRO} --build-arg KUBERNETES_VERSION=${KUBERNETES_VERSION}"; \
	else \
		echo "Building core image (no Kubernetes distribution)"; \
		KUBERNETES_ARGS=""; \
	fi; \
	docker build ${PROGRESS_FLAG} -t ${INIT_IMAGE_NAME} --platform=${ARCH} --load \
		-f build/Dockerfile.kairos \
		--build-arg BASE_IMAGE=${IMAGE_NAME} \
		--build-arg TRUSTED_BOOT=$$TRUSTED_BOOT \
		--build-arg VERSION=${VERSION} \
		--build-arg FIPS=${FIPS} \
		--build-arg MODEL=${MODEL} \
		$$KUBERNETES_ARGS .
	@echo "Kairos image built successfully"


run:
	@docker run -it ${IMAGE_NAME}

clean:
	@docker rmi ${IMAGE_NAME}

grub-iso:
	@echo "Building BIOS ISO image..."
	@docker run --privileged -v /var/run/docker.sock:/var/run/docker.sock -v ${PWD}/build/:/output --platform=${ARCH} ${AURORA_IMAGE} build-iso --output /output/ docker:${INIT_IMAGE_NAME} && \
	echo "GRUB ISO image built successfully at $$(ls -t1 build/kairos-hadron-*.iso | head -n1)"

# Build an ISO image
trusted-iso:
	@echo "Building Trusted Boot ISO image..."
	@docker run -v /var/run/docker.sock:/var/run/docker.sock --platform=${ARCH} \
	-v $(CURRENT_DIR)/build/:/output \
	-v ${KEYS_DIR}:/keys \
	${AURORA_IMAGE} \
	build-uki \
	--output-dir /output/ \
	--public-keys /keys \
	--tpm-pcr-private-key /keys/tpm2-pcr-private.pem \
	--sb-key /keys/db.key \
	--sb-cert /keys/db.pem \
	--output-type iso \
	--sdboot-in-source \
	docker:${INIT_IMAGE_NAME} && \
	echo "Trusted Boot ISO image built successfully at $$(ls -t1 build/kairos-hadron-*-uki.iso | head -n1)"

# Default ISO is the Grub ISO
build-iso:
	@if [ "${BOOTLOADER}" = "systemd" ]; then \
		$(MAKE) --no-print-directory trusted-iso; \
	else \
		$(MAKE) --no-print-directory grub-iso; \
	fi


MEMORY ?= 2096
# UEFI firmware for run-qemu ARCH=arm64. The path differs per distro (Debian's
# qemu-efi-aarch64 ships AAVMF_CODE.fd, Fedora and Arch use edk2).
ARM64_FIRMWARE ?= /usr/share/AAVMF/AAVMF_CODE.fd
## Defaults to the newest ISO grub-iso or trusted-iso wrote to build/.
ISO_FILE ?= $(shell ls -t1 build/kairos-hadron-*.iso 2>/dev/null | head -n1)

run-qemu:
	@if [ -z "$(ISO_FILE)" ]; then \
		echo "run-qemu: no build/kairos-hadron-*.iso found. Run 'make build-iso' first or set ISO_FILE." >&2; \
		exit 1; \
	fi
	@if [ ! -e "$(ISO_FILE)" ]; then \
		echo "run-qemu: ISO_FILE '$(ISO_FILE)' does not exist." >&2; \
		exit 1; \
	fi
	@if [ ! -e disk.img ]; then \
		qemu-img create -f qcow2 disk.img 40g; \
	fi
ifeq ($(ARCH),riscv64)
	qemu-system-riscv64 \
		-machine virt \
		-m $(MEMORY) \
		-smp cores=2 \
		-nographic \
		-serial mon:stdio \
		-bios /usr/share/qemu/opensbi-riscv64-generic-fw_dynamic.bin \
		-kernel /usr/share/qemu/u-boot.bin \
		-device virtio-blk-device,drive=hd0 \
		-drive file=disk.img,format=qcow2,id=hd0 \
		-device virtio-blk-device,drive=cd0 \
		-drive file=$(ISO_FILE),format=raw,id=cd0,if=none
else ifneq (,$(filter arm64 aarch64,$(ARCH)))
	qemu-system-aarch64 \
		-machine virt \
		-cpu max \
		-m $(MEMORY) \
		-smp cores=2 \
		-nographic \
		-serial mon:stdio \
		-rtc base=utc,clock=rt \
		-bios $(ARM64_FIRMWARE) \
		-device virtio-blk-pci,drive=hd0 \
		-drive file=disk.img,format=qcow2,id=hd0,if=none \
		-device virtio-blk-pci,drive=cd0 \
		-drive file=$(ISO_FILE),format=raw,id=cd0,if=none
else
	qemu-system-x86_64 \
		-m $(MEMORY) \
		-smp cores=2 \
		-nographic \
		-serial mon:stdio \
		-rtc base=utc,clock=rt \
		-chardev socket,path=qga.sock,server,nowait,id=qga0 \
		-device virtio-serial \
		-device virtserialport,chardev=qga0,name=org.qemu.guest_agent.0 \
		-drive if=virtio,media=disk,file=disk.img \
		-drive if=ide,media=cdrom,file=$(ISO_FILE)
endif


# Kconfig probes the compiler and assembler it will build with, so every config is
# resolved with a gcc for its target. A host gcc would drop arm64 and riscv64 options
# (ARM64_MTE, ARM64_SME, RISCV_ISA_V, ...) that the real build brings back with its own
# olddefconfig, and a pinned option would not stay pinned. The assembler matters too:
# ARM64_LSUI needs binutils 2.45 or newer. So the gcc here has the major of GCC_VERSION,
# its binutils is not older than BINUTILS_VERSION, and the arm64 and riscv64 cross
# toolchains are full linux-gnu ones that can link (CC_CAN_LINK, INT128). Debian ships
# versioned gcc and cross gcc packages, so the gcc major follows the Dockerfile.
# tests/kernel-config-cross-compile.sh checks these versions.
update-kernel-configs:
	@echo "Running olddefconfig for kernel $(KERNEL_VERSION)..."
	@docker run --rm \
		-v $(PWD)/files/kernel:/configs \
		-v $(PWD)/hack:/hack:ro \
		$(KERNEL_CONFIG_IMAGE) sh -c ' \
			apt-get update -qq && \
			DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends \
				$(KERNEL_CONFIG_PACKAGES) >/dev/null && \
			printf '"'"'#!/bin/sh\necho "v$(DWARVES_VERSION)"\n'"'"' > /usr/local/bin/pahole && chmod +x /usr/local/bin/pahole && \
			wget https://cdn.kernel.org/pub/linux/kernel/v$$(echo $(KERNEL_VERSION) | cut -d. -f1).x/linux-$(KERNEL_VERSION).tar.xz && \
			tar xf linux-$(KERNEL_VERSION).tar.xz && \
			cd linux-$(KERNEL_VERSION) && \
			for cfg in cloud default; do \
				echo "==> $$cfg.config (x86_64)" && \
				cp /configs/$$cfg.config .config && \
				make ARCH=x86_64 HOSTCC=gcc-$(KERNEL_CONFIG_GCC) CC=gcc-$(KERNEL_CONFIG_GCC) olddefconfig && \
				sh /hack/normalize-kernel-config.sh --update /configs/$$cfg.config .config; \
			done && \
			for cfg in cloud default; do \
				echo "==> $$cfg-arm64.config (arm64)" && \
				cp /configs/$$cfg-arm64.config .config && \
				make ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- HOSTCC=gcc-$(KERNEL_CONFIG_GCC) CC=aarch64-linux-gnu-gcc-$(KERNEL_CONFIG_GCC) olddefconfig && \
				sh /hack/normalize-kernel-config.sh --update /configs/$$cfg-arm64.config .config; \
			done && \
			for cfg in cloud default; do \
				echo "==> $$cfg-riscv64.config (riscv)" && \
				cp /configs/$$cfg-riscv64.config .config && \
				make ARCH=riscv CROSS_COMPILE=riscv64-linux-gnu- HOSTCC=gcc-$(KERNEL_CONFIG_GCC) CC=riscv64-linux-gnu-gcc-$(KERNEL_CONFIG_GCC) olddefconfig && \
				sh /hack/normalize-kernel-config.sh --update /configs/$$cfg-riscv64.config .config; \
			done'
	@echo "Done. Review the diff and commit the updated configs."

.PHONY: components
components: ## Generate components.json + components.md for the working tree
	./hack/gen-components.sh --format both --out-dir .

.PHONY: test-components
test-components: ## Run the component-generator shell tests
	sh ./hack/gen-components_test.sh
	sh ./hack/gen-components_shipped_test.sh
	sh ./hack/gen-manifests_context_test.sh
	sh ./hack/gen-manifests_shipped_test.sh
	node ./hack/components-template_test.js
