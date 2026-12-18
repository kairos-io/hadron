# Kernel module load test

A kernel module that compiles is not a module that loads. The `test` stage of a
kernel-module layer (`drbd`, `zfs`) boots the kernel of the Hadron release the
build is for and inserts the module into it. The three scripts here do that.

## What it checks

- The layer ships a module for the kernel that Hadron release runs.
- After `depmod`, `modprobe` resolves the module name to the file of the layer
  under `updates/`, and not to a module of the same name that the kernel ships.
  The default Hadron kernels ship DRBD 8.4 as `drbd`, so a DRBD 9 layer that
  loses here gives a node that runs DRBD 8 and reports no error.
- The kernel takes the module and every dependency `modprobe` lists for it.
- The loaded module reports the version the layer is tagged with.
- A module signed with the key the kernel signs its own modules with is loaded
  with `module.sig_enforce=1` on the kernel command line. That is how the
  kernel treats modules under Secure Boot.

## How it runs

| Script | Runs on | What it does |
|---|---|---|
| `prepare.sh MODULE...` | the Hadron base image with the layer copied over it | Runs `depmod`, asks `modprobe --show-depends` what it would insert for each module, and packs those files into an initramfs with a static busybox and `init`. |
| `boot.sh ARCH MODULE=VERSION...` | an image with QEMU, on the architecture of the build machine | Boots that kernel and initramfs under QEMU, without KVM so it works inside a build, and reads the result off the serial console. |
| `init` | the guest, as PID 1 | Inserts the modules in order, prints what the kernel did with each, and powers off. |

The Dockerfile of a layer has three stages for it, `load-test-busybox`,
`load-test-image` and `load-test`, and its `test` stage copies the result, so
building `--target test` runs the load test. `docker-bake.hcl` passes this
directory as the build context `kernel-load-test`.

From the `layers` directory:

```bash
ruby scripts/kernels.rb override
docker buildx bake drbd-k7-3-8 \
  --set '*.target=test' --set '*.output=type=cacheonly' --set '*.platform=linux/amd64'
```

That build is unsigned. To sign the module, pass a key and the sha256 of its
certificate. The CI key in this repository is public and only good for trying
the build:

```bash
key=$(realpath ../files/kernel/module-signing/ci-signing-key.pem)
MODULE_SIGNING_CERT_FPR=$(sh ../files/kernel/module-signing/module-signing-key.sh fingerprint "$key") \
  docker buildx bake drbd-k7-3-8 \
  --set '*.target=test' --set '*.output=type=cacheonly' --set '*.platform=linux/amd64' \
  --set "*.secrets=id=module-signing-key,src=$key"
```

## Reading the result

A build that passes ends with two lines:

```text
pass: drbd=9.3.5 on kernel 7.3.8-hadron
signature: trusted, signatures enforced: yes
```

| `signature` | Meaning |
|---|---|
| `trusted` | Signed with the key the kernel signs its own modules with. The test ran with signatures enforced, so the module loads under Secure Boot. |
| `untrusted` | Signed with another key. The module loads only while the kernel does not enforce signatures. Every pull request build is like this, because it signs with the public CI key. So is a build for a Hadron release whose kernel was signed with a key made for that one build, which is the case for v0.7.0. |
| `unsigned` | Built without a key. Same limit as `untrusted`. |

When it fails, the message says which check failed, and for a module the kernel
refused the whole console is printed above it:

| Message | Cause |
|---|---|
| `this Hadron image runs kernel X, and the layer ships no module for it` | The build is for another kernel than its Hadron release runs. Check the entry in `kernels.yaml`. |
| `modprobe resolves M to ..., not to the module of the layer` | The module is not under `updates/`, so a module the kernel ships wins. |
| `a module did not load` | The kernel refused it. Look in the console for `Loading of unsigned module is rejected`, `invalid module format` or `disagrees about version of symbol`. |
| `M loaded as version 'X', expected Y` | Another module of that name was loaded. |
| `the kernel did not get as far as the load test` | The guest did not boot, or took more than the 15 minutes `boot.sh` gives it. |

## What it does not check

- Only the kernel of the plain `hadron` image is booted. The module is built
  against that kernel and does not load on the cloud kernel of `hadron-cloud`.
  The FIPS images are not tested.
- The module is inserted and nothing more. No DRBD resource is brought up and
  no pool is created.
- amd64 and arm64 only. On another architecture `boot.sh` reports that it
  skipped the test.
- These scripts are not part of the recipe a published kernel build is compared
  against, so a change here alone rebuilds nothing. Run the layers workflow by
  hand with `rebuild` to try a change on every kernel.
