# Hadron layers

This directory holds the layers that used to live in kairos-io/hadron-layers. It sits in the Hadron repository so a Hadron kernel bump and the kernel-module layers built for it are tracked in one place. `.dockerignore` drops this directory from the Hadron build context, so nothing here changes the Hadron image or its cache, and `.github/workflows/layers*.yml` build it on their own. Run every command below from this directory.

A collection of pre-built layers for [Hadron](https://github.com/kairos-io/hadron). Each layer compiles a software component from source using the Hadron toolchain and publishes a minimal OCI image containing only the runtime binaries and their shared-library dependencies.

Images are published to `ghcr.io/kairos-io/hadron-layers/<name>` and are indexed with copy-ready pull commands, tag history and pinned digests at [kairos-io.github.io/hadron-layers](https://kairos-io.github.io/hadron-layers/) (raw data at [`releases.json`](https://kairos-io.github.io/hadron-layers/releases.json), individual layer pages at `#/<layer>` and `#/<layer>/<tag>`).

They can be used to extend a Hadron base system:

```dockerfile
FROM ghcr.io/kairos-io/hadron:VERSION
COPY --from=ghcr.io/kairos-io/hadron-layers/git:latest / /
```

Each compatible layer build also publishes unsigned system extension images as
OCI artifacts:

```text
ghcr.io/kairos-io/hadron-layers/sysext/<name>:<software-version>-<arch>
```

A kernel-module layer publishes one per kernel as well, see
[Kernel-module layers](#kernel-module-layers):
`<software-version>-k<kernel-version>-<arch>`.

Every layer gets a sysext. Add a package to the `publishing.sysext.skip` list in
`publishing.yaml` to skip sysext creation and publication for it. This file
contains repository publishing settings so more artifact policies can be added
without embedding them in the workflow.

A sysext only merges `/usr/bin`, `/usr/lib`, `/usr/sbin` and `/usr/share`, so a
layer must not install files under `/usr/libexec`. AuroraBoot warns when it
finds any.

Use an immutable digest from the releases index when you pull one:

```bash
oras pull ghcr.io/kairos-io/hadron-layers/sysext/git@sha256:<manifest-digest>
```

The artifact contains `<name>.sysext.raw` with media type
`application/vnd.kairos.sysext.raw`. These public artifacts are unsigned
because Trusted Boot requires keys that belong to the target deployment. Sign
the raw image with those keys before using it in a Trusted Boot environment.

Each layer version in `releases.json` has a `sysext` object. Available
architectures appear as `tags[].sysext.amd64.oci` and
`tags[].sysext.arm64.oci`; each value is a digest-pinned OCI reference. The
object is empty when no sysext is available for that version.

### On a Kairos node

`releases.json` is the extension catalog Kairos searches by default, so a bare
layer name resolves against this repository with no configuration:

```bash
kairos-agent sysext install fwupd
kairos-agent sysext enable --active --now fwupd
```

`--version` takes an exact version or a semver constraint, and an
`oci://` reference installs a pinned artifact directly. The same names,
versions and references go under `install.extensions` in a cloud config to
install an extension at install time, and `extensions.catalogs` replaces the
default index with your own.

Because these artifacts are unsigned, a default Kairos node downloads and
enables them but does not merge them: systemd refuses an extension it cannot
verify. Set `extensions.ignore_signatures: true` to accept them, or re-sign
the raw image with your own keys, which is the only option under Trusted Boot.

> **Found a bug, or want to request a feature?** Open it on
> [kairos-io/kairos](https://github.com/kairos-io/kairos/issues), including
> issues about this repository. Every Kairos issue lives in one place, so you
> never have to work out which repository to file against.

## Available layers

| Layer | Image | Support | Description |
|-------|-------|---------|-------------|
| `git` | `ghcr.io/kairos-io/hadron-layers/git` | official | Git version control system |
| `gpg` | `ghcr.io/kairos-io/hadron-layers/gpg` | official | GnuPG and its runtime libraries |
| `fwupd` | `ghcr.io/kairos-io/hadron-layers/fwupd` | official | Firmware update daemon |
| `drbd` | `ghcr.io/kairos-io/hadron-layers/drbd` | official | Out-of-tree DRBD 9 kernel module and drbd-utils |
| `zfs` | `ghcr.io/kairos-io/hadron-layers/zfs` | official | OpenZFS kernel module and userspace tools |
| `tailscale` | `ghcr.io/kairos-io/hadron-layers/tailscale` | official | Tailscale node agent (tailscaled) and CLI |
| `htop` | `ghcr.io/kairos-io/hadron-layers/htop` | official | Interactive process viewer |
| `smartmontools` | `ghcr.io/kairos-io/hadron-layers/smartmontools` | official | Disk health tools: smartctl and the smartd daemon |
| `qemu-guest-agent` | `ghcr.io/kairos-io/hadron-layers/qemu-guest-agent` | official | QEMU guest agent (qemu-ga) for virtual machines |
| `containerd-shim-wasmtime` | `ghcr.io/kairos-io/hadron-layers/containerd-shim-wasmtime` | official | containerd shim for WebAssembly workloads on wasmtime (runwasi) |
| `containerd-shim-spin` | `ghcr.io/kairos-io/hadron-layers/containerd-shim-spin` | official | containerd shim for Spin WebAssembly applications |
| `open-vm-tools` | `ghcr.io/kairos-io/hadron-layers/open-vm-tools` | official | VMware guest tools (vmtoolsd) for virtual machines |

Every layer declares who keeps its recipe working, as the OCI label
`io.kairos.hadron.layer.support` on the published image and as the `support`
field of each entry in [`releases.json`](https://kairos-io.github.io/hadron-layers/releases.json):

- **official** - maintained by the Kairos maintainers. The layer has an
  `updatecli.d/<name>.yaml` manifest, which `.github/workflows/layers-autobumper.yml` runs, so an
  upstream release reaches it within a day and a bump that breaks the build is
  caught here. CI refuses a layer that claims `official` without one.
- **community** - a contributed recipe, carried on a best-effort basis. It may
  go stale between upstream releases.

Both are built, tested and published by the same pipeline, so the image is as
trustworthy either way. The label is about who maintains the recipe, which is
why `org.opencontainers.image.vendor` stays `Kairos` for both.

A layer can also carry informational labels, copied into `releases.json` so a
consumer can filter on them. None is required, and a missing one means no claim:

| Label | `releases.json` field | Values | Default |
|-------|-----------------------|--------|---------|
| `io.kairos.hadron.layer.status` | `status` | `stable`, `beta`, `alpha` | `stable` |
| `io.kairos.hadron.layer.hadron-compat` | `hadron_compat` | semver range, e.g. `>=0.6.1`, `==0.6.1` | `*` |
| `io.kairos.hadron.layer.kernel-compat` | `kernel_compat` | semver range | `*` |
| `io.kairos.hadron.layer.kernel-version` | | exact kernel version, e.g. `7.3.8` | not set |

The compat fields are stored as text; the consumer evaluates the range. Add
them to a target with `merge(common_labels(...), { ... })`. A kernel-module
layer sets `kernel-compat` and `kernel-version` to the exact kernel it was
built for, through `kernel_labels()`.

## How it works

Each layer lives in its own subdirectory (e.g. `git/Dockerfile`) and follows this pattern:

1. **Build stage** - compiles from source using `ghcr.io/kairos-io/hadron-toolchain`.
2. **Merge stage** - collects all build outputs, then strips dev artifacts (headers `*.h`, static libs `*.a`, libtool archives `*.la`, pkg-config files `*.pc`, man pages, docs). Only runtime files remain.
3. **Final `default` stage** - `FROM scratch`, copying the filtered output. This is the published image.
4. **`test` stage** - `FROM ghcr.io/kairos-io/hadron:${HADRON_VERSION}`, layered with `default`, runs offline smoke tests (`RUN`) that exercise the built binaries. CI builds this stage first (amd64 only); if any `RUN` fails, the release build is skipped.

### Go layers

The `tailscale` layer is written in Go and deviates from the pattern above:

- `hadron-toolchain` is a musl **C** toolchain and ships no Go, so the build
  stage uses the upstream `golang` image. With `CGO_ENABLED=0` the binaries are
  fully static, which is also how Tailscale builds its own release binaries, so
  nothing links against the builder's libc and the layer drops onto Hadron
  unchanged. Renovate bumps the `golang` tag on the `FROM` line.
- There is no merge/strip stage: `go build` emits only the binaries, so there
  are no headers, static libs, man pages or docs to remove.
- The layer also ships service wiring under `/usr`, and nothing under `/etc`,
  so it works as a system extension: `tailscaled.service` carries in-unit
  defaults for `PORT` and `FLAGS` and treats `/etc/default/tailscaled` as an
  optional override, it is enabled statically through
  `/usr/lib/systemd/system/multi-user.target.wants/`, and a `tmpfiles.d`
  drop-in seeds `/etc/default/tailscaled` from `/usr/share/factory` on first
  boot.

### Kernel-module layers

The `drbd` and `zfs` layers are **out-of-tree kernel modules** and deviate from the pattern above:

- The toolchain image ships the kernel `.config`, `Module.symvers` and release strings under `/usr/share/kernel-misc`, but not the kernel source. The build stage fetches the matching kernel source, runs `modules_prepare`, then compiles the module against it.
- The module is installed into `/usr/lib/modules/$(KERNELRELEASE)/updates/` so `depmod` resolves it ahead of any in-tree module of the same name. The layer ships only the `*.ko`/`*.ko.zst` files under `updates/`; the consumer image is expected to run `depmod` at build/boot to regenerate the `modules.*` indexes.
- The `drbd` smoke test runs against `hadron-toolchain` (already pulled during the build; ships `kmod` for `modinfo`) rather than the `hadron` base image, and is purely static: it verifies the module is present under `updates/` and the userspace tools are installed. The `zfs` smoke test runs on the `hadron` base image instead, because its userspace links against `libudev`, which needs `libucontext` from the base image; it checks the module's vermagic against the toolchain kernel the layer was built for, runs `depmod` and `modprobe --dry-run` only when the base image carries that same kernel, and runs `zfs` and `zpool` up to the point where they ask for the module.
- The `zfs` userspace links against `libtirpc`, which musl does not provide. The layer builds it for linking only and relies on the copy already in the `hadron` base image at runtime.
- As a system extension only `/usr` of the `zfs` layer is merged, so its `/etc/zfs` is not available there; the module, tools and systemd units under `/usr` are. ZED reads its zedlets from `/etc/zfs/zed.d`, so that directory has to be provided separately.
- A kernel module is tied to the exact kernel of the toolchain image, so such layers give `HADRON_TOOLCHAIN_VERSION` a **default value**. This lets users `docker build` the layer standalone against another toolchain by overriding it. CI supplies it from `docker-bake.hcl`, once per kernel, as described below.

#### One build per kernel

A module only loads on the exact kernel it was built against: the vermagic string must match, and the symbol versions change between patch releases, so a module built for 7.3.6 does not load on 7.3.5 or 7.3.7. Hadron ships a new kernel often, and a node does not always run the newest Hadron, so each kernel-module layer is built for several kernels and each build is published under its own tag.

- **Which layers.** `KERNEL_LAYERS` in [`docker-bake.hcl`](docker-bake.hcl) names them (`drbd` and `zfs` today), each with the range of kernels its pinned upstream version builds against, as a semver constraint. It is the one place a layer opts in: the workflows read it and need no change.
- **Which kernels.** [`kernels.yaml`](kernels.yaml) lists at most four kernels, newest first: the kernel of the newest Hadron release and the distinct kernels Hadron shipped before it. Each entry names the kernel and the Hadron release whose `hadron-toolchain` image builds it; when several releases shipped the same kernel it names the newest of them. It is the only kernel list: `scripts/kernels.rb override` turns it into `docker-bake.override.json` for bake, and `scripts/layer-matrix.rb` reads it to plan the builds. A layer is built for every kernel of the list inside its range. A kernel outside it is skipped with a warning in the CI run, and the build goes on.
- **Tags and labels.** Each build is published as `<software-version>-k<kernel-version>`, for example `ghcr.io/kairos-io/hadron-layers/drbd:9.3.5-k7.3.8`, and carries `io.kairos.hadron.layer.kernel-version` and `io.kairos.hadron.layer.kernel-compat` set to that exact kernel. The plain `<software-version>` tag (`drbd:9.3.5`) keeps being published and points at the build for the newest kernel the layer builds for, so existing references keep working. Pick the tag that matches `uname -r` on the node, without the `-hadron` suffix:

  ```dockerfile
  FROM ghcr.io/kairos-io/hadron:v0.7.1
  COPY --from=ghcr.io/kairos-io/hadron-layers/drbd:9.3.5-k7.3.6 / /
  ```

- **When it rebuilds.** When a Hadron release finishes building, `.github/workflows/layers-release.yml` reads `ARG KERNEL_VERSION=` from the Dockerfile at the release tag. If the kernel is the one of the release before, nothing happens. If it is new, `scripts/kernels.rb add` puts it at the top of `kernels.yaml` and drops the oldest, and the workflow opens a pull request. Its run builds the layers for the new kernel, and merging it publishes them; the kernels already published are skipped, because each kernel build is labelled with a hash of its recipe and only rebuilt when that changes. A new upstream version of a layer changes the recipe and is built for every kernel of the list.
- **What is not rebuilt.** A build whose tag is already published from the same recipe is skipped, so a run only builds what is missing or changed. The recipe is a hash of the layer directory and of its resolved bake target, published as the label `io.kairos.hadron.layer.recipe`; any change to the layer, a bumped dependency included, rebuilds it for every kernel. A manual run of the build workflow with `rebuild` set rebuilds every kernel build. The other layers are built on every run as before.
- **zfs.** OpenZFS declares the newest kernel series each release supports (`Linux-Maximum` in its `META` file), and refuses to build against a newer one. `ZFS_LINUX_MAXIMUM` in `docker-bake.hcl` holds that value, and `updatecli.d/zfs.yaml` moves it together with `ZFS_VERSION`, so the `zfs` layer is built for the kernels its OpenZFS release supports and skipped with a warning for the others. This replaces the old `ZFS_HADRON_VERSION` pin, which held the layer on one older Hadron release.
- **Locally.** Run `ruby scripts/kernels.rb override` first. Then `docker buildx bake --print drbd` shows every kernel build of a layer, `docker buildx bake drbd` builds them all and `docker buildx bake drbd-k7-3-8` builds one. The test stage checks that the module was built for the kernel the target is labelled with, so a `kernels.yaml` entry that names the wrong release fails the build.

To make a new layer kernel-dependent, add it to `KERNEL_LAYERS` and write its target like the `drbd` one: `name = kernel_target("<layer>", k)`, `matrix = { k = kernels_for("<layer>") }`, `HADRON_TOOLCHAIN_VERSION = k.hadron` and `KERNEL_VERSION = k.version` in its arguments, labels merged with `kernel_labels(k)` and `tags = kernel_tags("<layer>", k)`. `tests/layers_policy_test.rb` refuses a layer that does one without the other.

## Toolchain and base versions

`HADRON_VERSION` is defined **once** in [`docker-bake.hcl`](docker-bake.hcl) and names the Hadron release for both images: the `hadron-toolchain` image a layer is built from and the `hadron` base image its test stage runs on. They come from the same release, so they must not differ. The bake file hands the value to each Dockerfile as the `HADRON_TOOLCHAIN_VERSION` and `HADRON_VERSION` build arguments. Updatecli bumps it, and no Dockerfile needs touching. All layers pick up the new version on the next build. The kernel-module layers are built from the Hadron release of each entry of `kernels.yaml` instead, see [One build per kernel](#one-build-per-kernel).

## Automation

- **Build & publish** - `.github/workflows/layers.yml` runs on every pull request and push to `main` that touches `layers/`, via `docker buildx bake`, building multi-arch images (`linux/amd64`, `linux/arm64`) and pushing to GHCR. It also builds `main` at 04:00 UTC every Sunday, Tuesday and Thursday, so a push run that failed is still published within a few days.
- **Version bumping** - `.github/workflows/layers-autobumper.yml` runs daily, using [updatecli](https://www.updatecli.io/) with every manifest in `updatecli.d/` to open PRs for new upstream releases. It is separate from the Hadron autobumper, which runs `updatecli.d/` at the root of the repository. Kernels are not bumped there: see [One build per kernel](#one-build-per-kernel).
- **Bot pull requests** - the pull requests the autobumper opens are reviewed and merged like any other pull request. There is no workflow that approves or merges them.
- **Releases page** - still built by kairos-io/hadron-layers from the same GHCR packages. Moving it here is not part of this change.

## Adding a new layer

1. Create a new directory (e.g. `myapp/`) with a `Dockerfile` that follows the build → merge → `FROM scratch AS default` → `ARG HADRON_VERSION` + `FROM ghcr.io/kairos-io/hadron:${HADRON_VERSION} AS test` pattern. The `test` stage must `COPY --from=default / /` and add offline `RUN` steps that exercise the shipped binaries.
2. Add a target to `docker-bake.hcl` passing `HADRON_TOOLCHAIN_VERSION = HADRON_VERSION` and `HADRON_VERSION = HADRON_VERSION`, plus OCI labels via `common_labels("myapp", "One-line description", "official")` (the description surfaces on the releases page). The third argument is the support level above: pass `"community"` for a contributed recipe nobody has signed up to maintain, and skip step 3.
3. Add an updatecli config under `updatecli.d/myapp.yaml` to track upstream releases. The autobumper picks up every manifest in that directory.

The releases page auto-discovers layers from `docker-bake.hcl`, so no site edits are needed.
