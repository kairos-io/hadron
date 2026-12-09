package hadron_test

// image_structure_test.go contains fast, VM-free structural checks that
// introspect an already-built Hadron CONTAINER OCI image. Unlike the rest of
// the suite, these specs do NOT use peg/QEMU. They run the image with the
// local container runtime (docker by default) and assert on the contents of
// the rootfs.
//
// The image reference is taken from the CONTAINER_IMAGE env var. If it is
// unset, the whole Describe is skipped. The container runtime can be
// overridden with CONTAINER_RUNTIME (defaults to "docker").
//
// Prerequisites:
//   - A Hadron container image. Either build one with `make build-hadron`,
//     which tags it `hadron:local` (`hadron-trusted:local` with
//     BOOTLOADER=systemd), or pull the published one with
//     `docker pull ghcr.io/kairos-io/hadron:main`.
//   - A working `docker` (or other CONTAINER_RUNTIME) on the host.
//
// Run locally against an image you just built:
//
//	CONTAINER_IMAGE=hadron:local \
//	  go run github.com/onsi/ginkgo/v2/ginkgo --label-filter image-structure ./tests/
//
// Or against the published image, with a custom runtime:
//
//	CONTAINER_IMAGE=ghcr.io/kairos-io/hadron:main CONTAINER_RUNTIME=podman \
//	  go run github.com/onsi/ginkgo/v2/ginkgo --label-filter image-structure ./tests/
//
// Specs that only apply to the full image carry the "full-image" label so CI
// can run them against the full image alone.

import (
	"encoding/json"
	"fmt"
	"os"
	"os/exec"
	"regexp"
	"strings"

	. "github.com/onsi/ginkgo/v2"
	. "github.com/onsi/gomega"
)

// crashSignalExitCodes mirrors the crash-signal logic in
// files/verify_binaries.sh. A binary that exits with one of these codes
// (128 + signal) was killed by a crash signal rather than exiting cleanly.
//
//	139 = SIGSEGV (Segmentation fault)
//	132 = SIGILL  (Illegal instruction)
//	134 = SIGABRT (Abort)
//	133 = SIGTRAP (Trace/breakpoint trap)
//	136 = SIGFPE  (Floating point exception)
//	138 = SIGBUS  (Bus error)
var crashSignalExitCodes = map[int]string{
	139: "SIGSEGV",
	132: "SIGILL",
	134: "SIGABRT",
	133: "SIGTRAP",
	136: "SIGFPE",
	138: "SIGBUS",
}

// missingBinaryExitCodes are the exit codes the container runtime returns
// when it cannot start the entrypoint at all.
//
//	126 = found but not executable
//	127 = not found
var missingBinaryExitCodes = map[int]string{
	126: "not executable",
	127: "not found",
}

var _ = Describe("hadron container image structure", Label("image-structure"), func() {
	var (
		image   string
		runtime string
		arch    string
	)

	// runInImage executes `<runtime> run --rm --entrypoint <bin> <image> <args...>`
	// and returns combined stdout+stderr, the process exit code, and any error
	// starting the process. Note: a non-zero exit code from the in-container
	// program is NOT returned as err (err is reserved for failures to launch
	// the runtime itself).
	runInImage := func(bin string, args ...string) (string, int, error) {
		runArgs := []string{"run", "--rm", "--entrypoint", bin, image}
		runArgs = append(runArgs, args...)
		cmd := exec.Command(runtime, runArgs...)
		out, err := cmd.CombinedOutput()
		exitCode := 0
		if err != nil {
			if exitErr, ok := err.(*exec.ExitError); ok {
				exitCode = exitErr.ExitCode()
				// The runtime ran fine; the in-container command exited
				// non-zero. That is not a launch failure.
				err = nil
			}
		}
		return string(out), exitCode, err
	}

	// shInImage runs an arbitrary shell snippet inside the image via
	// `sh -c '<script>'`. Returns trimmed combined output and exit code.
	shInImage := func(script string) (string, int) {
		out, code, err := runInImage("sh", "-c", script)
		Expect(err).ToNot(HaveOccurred(), "failed to invoke %q: %s", runtime, out)
		return strings.TrimSpace(out), code
	}

	// runsWithoutCrashing fails when bin is missing from the image or is
	// killed by a crash signal. Any other exit code passes: the table only
	// cares that the binary loads and runs.
	runsWithoutCrashing := func(bin string, args ...string) {
		out, code, err := runInImage(bin, args...)
		Expect(err).ToNot(HaveOccurred(),
			"failed to invoke %q: %s", runtime, out)
		if reason, missing := missingBinaryExitCodes[code]; missing {
			Fail(fmt.Sprintf("%s could not run: %s (exit code %d):\n%s",
				bin, reason, code, out))
		}
		if sig, crashed := crashSignalExitCodes[code]; crashed {
			Fail(fmt.Sprintf("%s crashed with %s (exit code %d):\n%s",
				bin, sig, code, out))
		}
	}

	// skipUnlessFullImage skips specs that assert on bootable-OS hardening files
	// (sshd config, sysctl, modprobe, login.defs). Those ship only in the full
	// image (the `default`/full-image-final target); the minimal `container`
	// target — which CI structure-tests — deliberately omits them. systemd is
	// present only in the full image, so it is a reliable discriminator.
	skipUnlessFullImage := func() {
		out, code := shInImage("test -x /usr/lib/systemd/systemd && echo full")
		if code != 0 || !strings.Contains(out, "full") {
			Skip("minimal container base ships no bootable-OS hardening files " +
				"(sshd/sysctl/modprobe/login.defs); these specs apply to the full image only")
		}
	}

	BeforeEach(func() {
		image = os.Getenv("CONTAINER_IMAGE")
		if image == "" {
			Skip("CONTAINER_IMAGE is not set; skipping VM-free container image " +
				"structure checks. Set CONTAINER_IMAGE to a built/pulled Hadron " +
				"image (e.g. ghcr.io/kairos-io/hadron:main) to run these specs.")
		}

		runtime = os.Getenv("CONTAINER_RUNTIME")
		if runtime == "" {
			runtime = "docker"
		}

		// Detect the architecture inside the container so the rest of the
		// checks can tolerate x86_64/aarch64/riscv64 differences.
		out, _, err := runInImage("uname", "-m")
		Expect(err).ToNot(HaveOccurred(),
			"could not run %q against image %q: %s", runtime, image, out)
		arch = strings.TrimSpace(out)
		Expect(arch).ToNot(BeEmpty(), "uname -m returned empty output")
	})

	It("reports ID=hadron in /etc/os-release", func() {
		out, code := shInImage("cat /etc/os-release")
		Expect(code).To(Equal(0), out)
		Expect(out).To(ContainSubstring("ID=hadron"))
	})

	It("ships a parseable per-image component manifest", func() {
		// Every shipped image carries /usr/lib/hadron/components.json: a flat
		// { "name": "version" } map generated at build time from the
		// Dockerfile's ARG *_VERSION defaults, filtered to what the image
		// actually ships. See the `components` stage in the Dockerfile and
		// hack/gen-components.sh.
		out, code := shInImage("cat /usr/lib/hadron/components.json")
		Expect(code).To(Equal(0),
			"expected /usr/lib/hadron/components.json to exist; output: %s", out)

		manifest := map[string]string{}
		Expect(json.Unmarshal([]byte(out), &manifest)).To(Succeed(),
			"components.json is not a flat string map:\n%s", out)
		Expect(manifest).ToNot(BeEmpty(), "component manifest is empty")

		// curl + openssl ship in both the minimal container and the full image.
		Expect(manifest).To(HaveKey("curl"))
		Expect(manifest).To(HaveKey("openssl"))
		Expect(manifest["curl"]).ToNot(BeEmpty(), "curl version is empty")
	})

	It("ships the musl dynamic loader for the current arch", func() {
		loader := fmt.Sprintf("/lib/ld-musl-%s.so.1", arch)
		out, code := shInImage(fmt.Sprintf("test -e %s && echo OK", loader))
		Expect(code).To(Equal(0),
			"expected musl loader %s to exist; output: %s", loader, out)
		Expect(out).To(ContainSubstring("OK"))
	})

	It("does NOT ship glibc (no ld-linux*.so* or libc.so.6)", func() {
		// find prints nothing when there are no matches; we assert the
		// output is empty so any glibc artifact fails the spec loudly.
		out, code := shInImage(
			"find /lib /usr/lib \\( -name 'ld-linux*.so*' -o -name 'libc.so.6' \\) 2>/dev/null")
		Expect(code).To(Equal(0), out)
		Expect(out).To(BeEmpty(),
			"found glibc artifacts that should not be present:\n%s", out)
	})

	DescribeTable("core binaries run without crashing",
		runsWithoutCrashing,
		Entry("bash", "bash", "--version"),
		Entry("busybox", "busybox", "--help"),
		Entry("openssl", "openssl", "version"),
		Entry("curl", "curl", "--version"),
		Entry("rsync", "rsync", "--version"),
		Entry("grep", "grep", "--version"),
		Entry("find", "find", "--version"),
		Entry("getent", "getent", "passwd", "root"),
		Entry("nslookup", "nslookup", "localhost"),
	)

	// systemd and openssh ship in the full image only.
	Describe("full-image binaries", Label("full-image"), func() {
		BeforeEach(skipUnlessFullImage)

		DescribeTable("run without crashing",
			runsWithoutCrashing,
			Entry("systemctl", "systemctl", "--version"),
			Entry("sshd", "sshd", "-V"),
		)
	})

	// Third-party provisioning scripts (k3s installers and friends) assume
	// these classic utilities exist, so pin their presence explicitly.
	It("ships utilities third-party scripts expect", func() {
		for _, bin := range []string{"getent", "flock", "hostname", "nslookup"} {
			out, code := shInImage("command -v " + bin)
			Expect(code).To(Equal(0), "%s missing from image: %s", bin, out)
		}
	})

	// The Kairos installer offers a timezone only when the zone database
	// exists, and links /etc/localtime to a file under it; see
	// kairos-io/kairos#5528.
	It("ships the IANA time zone database", func() {
		for _, zone := range []string{"UTC", "Europe/Rome", "America/New_York"} {
			out, code := shInImage("head -c 4 /usr/share/zoneinfo/" + zone)
			Expect(code).To(Equal(0), "zone %s missing: %s", zone, out)
			Expect(out).To(Equal("TZif"), "zone %s is not a TZif file", zone)
		}
		out, code := shInImage("grep -c Europe/Rome /usr/share/zoneinfo/zone1970.tab")
		Expect(code).To(Equal(0), "zone1970.tab missing or does not list Europe/Rome: %s", out)
	})

	It("resolves /bin/sh to bash", func() {
		out, code := shInImage("readlink -f /bin/sh")
		Expect(code).To(Equal(0), out)
		Expect(out).To(HaveSuffix("bash"),
			"expected /bin/sh to resolve to bash, got %q", out)
	})

	It("ships no static archives (*.a)", func() {
		out, code := shInImage("find / -name '*.a' 2>/dev/null")
		Expect(code).To(Equal(0), out)
		Expect(out).To(BeEmpty(),
			"found static archives that should be stripped:\n%s", out)
	})

	It("ships no python bytecode (*.pyc / __pycache__)", func() {
		out, code := shInImage(
			"find / \\( -name '*.pyc' -o -name '__pycache__' \\) 2>/dev/null")
		Expect(code).To(Equal(0), out)
		Expect(out).To(BeEmpty(),
			"found python bytecode artifacts that should be removed:\n%s", out)
	})

	DescribeTable("top-level dirs are symlinks into usr",
		func(dir, wantTarget string) {
			// -L: path is a symlink. Then compare the readlink target.
			out, code := shInImage(fmt.Sprintf(
				"test -L %s && readlink %s", dir, dir))
			Expect(code).To(Equal(0),
				"expected %s to be a symlink; output: %s", dir, out)
			Expect(out).To(ContainSubstring(wantTarget),
				"expected %s to point into usr (got %q)", dir, out)
		},
		Entry("/sbin -> usr/bin", "/sbin", "usr"),
		Entry("/lib -> usr/lib", "/lib", "usr"),
		Entry("/bin -> usr/bin", "/bin", "usr"),
	)

	// The firmware layout lands in the full image only (the last RUN in the
	// full-image-final stage), so these specs skip on the minimal container
	// base. The full image is what downstream consumers pull, so a regression
	// here is worth catching without booting anything.
	Describe("firmware layout", Label("firmware-layout", "full-image"), func() {
		BeforeEach(skipUnlessFullImage)

		It("keeps /usr/lib/firmware a real directory", func() {
			// As a symlink onto the persistent mount it hid the image's own
			// blobs on a fresh install, and it made a firmware sysext
			// unmergeable: overlayfs merges a directory but an upper directory
			// replaces a lower symlink outright.
			out, code := shInImage(
				"test -d /usr/lib/firmware && ! test -L /usr/lib/firmware && echo OK")
			Expect(code).To(Equal(0),
				"/usr/lib/firmware must be a real directory, got: %s", out)
			Expect(out).To(ContainSubstring("OK"))
		})

		It("points /usr/lib/firmware/updates at the persistent mount", func() {
			// The kernel searches /lib/firmware/updates before /lib/firmware,
			// so this symlink is the operator override slot and needs no
			// firmware_class.path on the cmdline.
			out, code := shInImage(
				"test -L /usr/lib/firmware/updates && readlink /usr/lib/firmware/updates")
			Expect(code).To(Equal(0),
				"expected /usr/lib/firmware/updates to be a symlink, got: %s", out)
			Expect(out).To(Equal("/usr/local/lib/firmware"))
		})

		It("ships the override target as a real directory", func() {
			// /usr/local is where COS_PERSISTENT gets mounted. The directory
			// has to exist in the image or the updates symlink dangles before
			// the mount happens.
			out, code := shInImage(
				"test -d /usr/local/lib/firmware && ! test -L /usr/local/lib/firmware && echo OK")
			Expect(code).To(Equal(0),
				"/usr/local/lib/firmware must be a real directory, got: %s", out)
			Expect(out).To(ContainSubstring("OK"))
		})

		// kairos-io/kairos#5529. The kernel builds cfg80211 with
		// CFG80211_REQUIRE_SIGNED_REGDB, so it needs both the database and its
		// detached signature. Without them it logs "failed to load
		// regulatory.db" and keeps the world regulatory domain.
		DescribeTable("ships the signed wireless regulatory database",
			func(name string) {
				out, code := shInImage("test -s /usr/lib/firmware/" + name +
					" && ! test -L /usr/lib/firmware/" + name + " && echo OK")
				Expect(code).To(Equal(0),
					"/usr/lib/firmware/%s is missing, empty or a symlink: %s", name, out)
				Expect(out).To(ContainSubstring("OK"))
			},
			Entry("regulatory.db", "regulatory.db"),
			Entry("regulatory.db.p7s", "regulatory.db.p7s"),
		)
	})

	Describe("grub fonts", Label("grub-fonts", "full-image"), func() {
		// kairos-io/kairos#5334. grub only emits .pf2 files when its configure
		// found both a unifont source and a usable freetype, and a miss is not
		// a build error: the image shipped fontless for as long as the fonts
		// were never asked for. The symptom is one line in the GRUB config,
		// `loadfont unicode`, resolving to nothing, so gfxterm renders with no
		// font and kairos-agent logs three "did not find grub font" warnings on
		// every install.
		BeforeEach(func() {
			skipUnlessFullImage()
			if _, code := shInImage("test -d /usr/lib/grub"); code != 0 {
				Skip("this image carries no grub (systemd-boot variant); " +
					"the .pf2 fonts ship with the grub bootloader only")
			}
		})

		// The three names are agent/pkg/constants GetGrubFonts: what
		// kairos-agent walks the rootfs for and copies onto COS_STATE at
		// install time.
		DescribeTable("ships the font kairos-agent copies to the state partition",
			func(font string) {
				out, code := shInImage("test -s /usr/share/grub/" + font)
				Expect(code).To(Equal(0),
					"/usr/share/grub/%s is missing or empty; grub was built with no "+
						"FONT_SOURCE or without grub-mkfont. Output: %s", font, out)
			},
			Entry("ascii.pf2", "ascii.pf2"),
			Entry("euro.pf2", "euro.pf2"),
			Entry("unicode.pf2", "unicode.pf2"),
		)

		It("does not ship grub-mkfont, whose freetype is build-time only", func() {
			// freetype never reaches the image, so a shipped grub-mkfont would
			// be a binary with an unresolvable NEEDED entry.
			out, code := shInImage("test -e /usr/bin/grub-mkfont && echo PRESENT")
			Expect(code).ToNot(Equal(0),
				"grub-mkfont should have been removed from the image: %s", out)
		})
	})

	It("ships a valid sshd config that parses cleanly", Label("full-image"), func() {
		skipUnlessFullImage()
		// sshd policy hardening is owned by kairos-init's
		// 05-kairos-hardening.conf, not hadron. This test only verifies
		// that the raw hadron image's sshd_config still parses; the
		// effective STIG values are asserted post-boot by
		// assertSSHHardening in common_test.go, once kairos-init has
		// laid down its drop-in.
		out, code, err := runInImage("sshd", "-G")
		Expect(err).ToNot(HaveOccurred(), out)
		Expect(code).To(Equal(0), "sshd -G failed to parse the sshd config:\n%s", out)
	})

	It("lets an sshd_config.d drop-in override keywords the main file sets", Label("full-image"), func() {
		skipUnlessFullImage()
		// sshd keeps the first value it reads. The upstream sshd_config
		// sets AuthorizedKeysFile, so the Include must come before it or
		// a drop-in cannot change that keyword (kairos-io/kairos#5525).
		out, code := shInImage(
			"echo 'AuthorizedKeysFile /tmp/hadron-test/%u' > /etc/ssh/sshd_config.d/00-test.conf && " +
				"sshd -G | grep -i '^authorizedkeysfile '")
		Expect(code).To(Equal(0), out)
		Expect(strings.ToLower(out)).To(Equal("authorizedkeysfile /tmp/hadron-test/%u"),
			"the drop-in AuthorizedKeysFile must win over the main sshd_config")
	})

	It("offers only AES-256 ciphers in a FIPS image's effective sshd config", Label("full-image"), func() {
		skipUnlessFullImage()
		// Only FIPS builds ship 02-hadron-fips.conf. Run this against a
		// FIPS image (make build-hadron FIPS=fips) to check the cipher list
		// sshd actually resolves, not just the drop-in file
		// (kairos-io/kairos#6306).
		if _, code := shInImage("test -f /etc/ssh/sshd_config.d/02-hadron-fips.conf"); code != 0 {
			Skip("not a FIPS image: no 02-hadron-fips.conf")
		}
		out, code := shInImage("sshd -G | grep -i '^ciphers '")
		Expect(code).To(Equal(0), out)
		Expect(strings.ToLower(out)).To(Equal("ciphers aes256-gcm@openssh.com,aes256-ctr"),
			"a FIPS image must offer only AES-256 ciphers")
	})

	It("ships no non-FIPS sshd drop-in (kairos-init owns hardening)", Label("full-image"), func() {
		skipUnlessFullImage()
		// The only sshd drop-in a hadron image ships is
		// 02-hadron-fips.conf, and only in FIPS builds. Non-FIPS builds
		// must ship no drop-in at all: every hardening directive comes
		// from kairos-init's 05-kairos-hardening.conf at image-build
		// time. Regression guard against 01/02-non-fips/03 sneaking back
		// in and stealing directives from kairos-init under
		// first-value-wins.
		out, code := shInImage("ls /etc/ssh/sshd_config.d/ 2>&1")
		Expect(code).To(Equal(0), out)
		for _, forbidden := range []string{
			"01-hadron-stig.conf",
			"02-hadron-crypto.conf",
			"03-hadron.conf",
		} {
			Expect(out).ToNot(ContainSubstring(forbidden),
				"hadron must not ship %s; hardening belongs in kairos-init", forbidden)
		}
	})

	It("ships the STIG sysctl hardening drop-in", Label("full-image"), func() {
		skipUnlessFullImage()
		out, code := shInImage("cat /etc/sysctl.d/60-hadron-hardening.conf")
		Expect(code).To(Equal(0), out)
		for _, want := range []string{
			"kernel.kptr_restrict = 1",
			"kernel.dmesg_restrict = 1",
			"fs.protected_symlinks = 1",
			"net.ipv4.tcp_syncookies = 1",
		} {
			Expect(out).To(ContainSubstring(want),
				"sysctl hardening drop-in missing %q", want)
		}
	})

	It("sysctl hardening drop-in omits keys that break Kubernetes", Label("full-image"), func() {
		skipUnlessFullImage()
		// Forwarding, rp_filter, bridge-nf and user namespaces are owned by the
		// CNI/kubelet; shipping STIG's restrictive values for them breaks a k8s
		// node. Guard against a regression — checked against ACTIVE lines only so
		// the documented "DELIBERATELY OMITTED" comments don't trip the match.
		out, code := shInImage("cat /etc/sysctl.d/60-hadron-hardening.conf")
		Expect(code).To(Equal(0), out)
		var active strings.Builder
		for _, line := range strings.Split(out, "\n") {
			t := strings.TrimSpace(line)
			if t == "" || strings.HasPrefix(t, "#") {
				continue
			}
			active.WriteString(t + "\n")
		}
		for _, forbidden := range []string{
			"ip_forward", ".forwarding", "rp_filter",
			"bridge-nf-call", "max_user_namespaces",
		} {
			Expect(active.String()).ToNot(ContainSubstring(forbidden),
				"drop-in must not set Kubernetes/CNI-owned key %q", forbidden)
		}
	})

	It("ships the legacy-network-protocol blacklist", Label("full-image"), func() {
		skipUnlessFullImage()
		out, code := shInImage("cat /etc/modprobe.d/disable-legacy-net-protocols.conf")
		Expect(code).To(Equal(0), out)
		for _, mod := range []string{"dccp", "rds", "tipc", "atm", "ax25", "netrom"} {
			Expect(out).To(MatchRegexp(`(?m)^install\s+`+mod+`\s+/bin/false`),
				"blacklist must disable %q via install /bin/false", mod)
		}
	})

	It("ships STIG-hardened login.defs", Label("full-image"), func() {
		skipUnlessFullImage()
		out, code := shInImage("cat /etc/login.defs")
		Expect(code).To(Equal(0), out)
		Expect(out).To(MatchRegexp(`(?m)^PASS_MAX_DAYS\s+60\b`), "PASS_MAX_DAYS should be 60")
		Expect(out).To(MatchRegexp(`(?m)^LOG_OK_LOGINS\s+yes\b`), "LOG_OK_LOGINS should be yes")
		Expect(out).To(MatchRegexp(`(?m)^UMASK\s+077\b`), "UMASK should be 077")
	})

	// useradd -m and pam_mail both use the mail directory; if it is missing
	// every useradd prints "Creating mailbox file: No such file or directory".
	It("points MAIL_DIR and pam_mail at a directory the image ships", Label("full-image"), func() {
		skipUnlessFullImage()
		out, code := shInImage("cat /etc/login.defs")
		Expect(code).To(Equal(0), out)
		m := regexp.MustCompile(`(?m)^MAIL_DIR\s+(\S+)`).FindStringSubmatch(out)
		Expect(m).ToNot(BeNil(), "login.defs must set MAIL_DIR")
		mailDir := m[1]

		out, code = shInImage("test -d " + mailDir)
		Expect(code).To(Equal(0), "MAIL_DIR %s must exist in the image: %s", mailDir, out)

		out, code = shInImage("cat /etc/pam.d/system-login")
		Expect(code).To(Equal(0), out)
		Expect(out).To(MatchRegexp(`(?m)^session\s+optional\s+pam_mail\.so\s+dir=`+regexp.QuoteMeta(mailDir)+`\s`),
			"pam_mail dir must match MAIL_DIR %s", mailDir)
	})

	// audit-userspace ships in the full image so kairos-init can drop the
	// CIS Section 4 baseline rules; see kairos-io/kairos#4637. The stage
	// builds with `--disable-legacy-actions --without-libcap-ng
	// --without-io_uring --without-apparmor --without-golang
	// --without-python3` and installs to /sbin + /etc + /usr/lib.
	// Desktops ask org.freedesktop.locale1 for the system language and
	// keyboard layout (GNOME and COSMIC settings, their first-run setup), and
	// `localectl` is how a user changes them.
	Describe("locale daemon", Label("localed", "full-image"), func() {
		BeforeEach(skipUnlessFullImage)

		It("ships systemd-localed, its D-Bus service and localectl", func() {
			for _, path := range []string{
				"/usr/lib/systemd/systemd-localed",
				"/usr/lib/systemd/system/systemd-localed.service",
				"/usr/share/dbus-1/system-services/org.freedesktop.locale1.service",
			} {
				out, code := shInImage("test -e " + path)
				Expect(code).To(Equal(0), "%s missing from image: %s", path, out)
			}
			out, code := shInImage("command -v localectl")
			Expect(code).To(Equal(0), "localectl missing from image: %s", out)
		})
	})

	// wireguard-tools, nftables and cifs-utils ship in the default image only.
	// Cloud images do not carry them.
	Describe("base tools", Label("base-tools", "full-image"), func() {
		BeforeEach(skipUnlessFullImage)

		DescribeTable("run and print their version",
			func(want string, bin string, args ...string) {
				out, code, err := runInImage(bin, args...)
				Expect(err).ToNot(HaveOccurred(),
					"failed to invoke %q: %s", runtime, out)
				Expect(code).To(Equal(0), "%s %v failed: %s", bin, args, out)
				Expect(out).To(ContainSubstring(want))
			},
			Entry("wg", "wireguard-tools", "wg", "--version"),
			Entry("nft", "nftables", "nft", "--version"),
			Entry("mount.cifs", "mount.cifs", "mount.cifs", "-V"),
			// The BusyBox applets print no iproute2 banner, so these also
			// prove the real tools won over the applet links.
			Entry("ip", "iproute2", "ip", "-V"),
			Entry("ss", "iproute2", "ss", "-V"),
			Entry("tc", "iproute2", "tc", "-V"),
			Entry("bridge", "bridge utility", "bridge", "-V"),
		)

		It("resolves ip to iproute2, not to the BusyBox applet", func() {
			out, code := shInImage(
				"for p in /usr/sbin/ip /sbin/ip; do test -f \"$p\" && ! test -L \"$p\" || exit 1; done; command -v ip")
			Expect(code).To(Equal(0), "ip is not a regular file from iproute2: %s", out)
			Expect(out).To(MatchRegexp(`/(usr/)?sbin/ip$`))
		})

		It("parses the ip rule wg-quick adds for a full tunnel", func() {
			// The BusyBox applet fails here with "invalid argument 'not'".
			// Without CAP_NET_ADMIN the kernel refuses the rule, and that
			// refusal comes after parsing, so it proves the syntax is known.
			out, _, err := runInImage("ip", "rule", "add", "not", "fwmark", "51820", "table", "51820")
			Expect(err).ToNot(HaveOccurred(), "failed to invoke %q: %s", runtime, out)
			Expect(out).ToNot(ContainSubstring("invalid argument"), out)
			Expect(out).ToNot(ContainSubstring("Command line is not complete"), out)
		})

		It("ships wg-quick", func() {
			out, code := shInImage("command -v wg-quick")
			Expect(code).To(Equal(0), "wg-quick missing from image: %s", out)
		})

		It("ships mount.cifs where mount(8) looks for helpers", func() {
			out, code := shInImage("test -x /sbin/mount.cifs && test -x /usr/sbin/mount.smb3 && echo OK")
			Expect(code).To(Equal(0), "mount.cifs or mount.smb3 missing: %s", out)
			Expect(out).To(ContainSubstring("OK"))
		})

		It("ships libnftables and the libraries nft links against", func() {
			out, code := shInImage(
				"ls /usr/lib/libnftables.so.1 /usr/lib/libnftnl.so.* /usr/lib/libmnl.so.* /usr/lib/libtalloc.so.2 2>&1")
			Expect(code).To(Equal(0), "shared libraries missing: %s", out)
		})

		It("ships the nftables and wg-quick units", func() {
			out, code := shInImage(
				"cat /usr/lib/systemd/system/nftables.service /usr/lib/systemd/system/wg-quick@.service")
			Expect(code).To(Equal(0), "units missing: %s", out)
			Expect(out).To(ContainSubstring("ExecStart="))
		})

		It("leaves nftables.service disabled", func() {
			out, code := shInImage(
				"! ls /etc/systemd/system/*.wants/nftables.service /etc/systemd/system/*.wants/wg-quick.target 2>/dev/null | grep -q . && echo OK")
			Expect(code).To(Equal(0), "a base tool service is enabled: %s", out)
			Expect(out).To(ContainSubstring("OK"))
		})
	})

	Describe("audit userspace", Label("audit", "full-image"), func() {
		BeforeEach(skipUnlessFullImage)

		// The crash-signal table below cannot detect a missing binary: a
		// container run against a non-existent --entrypoint exits 127, and
		// 127 is not a crash signal, so the spec would pass silently.
		// Pin their presence explicitly first, same shape as
		// `ships utilities third-party scripts expect` above.
		It("ships audit binaries", func() {
			for _, bin := range []string{"auditd", "auditctl", "ausearch", "aureport", "augenrules", "audisp-syslog"} {
				out, code := shInImage("command -v " + bin)
				Expect(code).To(Equal(0), "%s missing from image: %s", bin, out)
			}
		})

		DescribeTable("audit binaries run without crashing",
			func(bin string, args ...string) {
				out, code, err := runInImage(bin, args...)
				Expect(err).ToNot(HaveOccurred(),
					"failed to invoke %q: %s", runtime, out)
				if sig, crashed := crashSignalExitCodes[code]; crashed {
					Fail(fmt.Sprintf("%s crashed with %s (exit code %d):\n%s",
						bin, sig, code, out))
				}
			},
			Entry("auditctl", "auditctl", "-v"),
			Entry("ausearch", "ausearch", "--version"),
			Entry("aureport", "aureport", "--version"),
			Entry("augenrules", "augenrules", "--version"),
			// audisp-syslog needs the <unistd.h> patch
			// (upstream PR linux-audit/audit-userspace#551) to compile at
			// all. If the patch ever falls out, the Docker build itself
			// fails, not this spec — the presence check above catches the
			// binary going missing for any other reason.
			Entry("audisp-syslog", "audisp-syslog", "--help"),
		)

		It("ships the auditd daemon", func() {
			// auditd exits non-zero without root/netlink but the binary must
			// be present. -h prints usage and exits cleanly.
			out, code := shInImage("test -x /sbin/auditd && echo OK")
			Expect(code).To(Equal(0), "/sbin/auditd missing: %s", out)
			Expect(out).To(ContainSubstring("OK"))
		})

		It("ships /etc/audit/auditd.conf", func() {
			out, code := shInImage("cat /etc/audit/auditd.conf")
			Expect(code).To(Equal(0), out)
			Expect(out).To(ContainSubstring("log_file"),
				"auditd.conf missing expected log_file directive")
		})

		It("ships /etc/audit/rules.d as a real directory", func() {
			// kairos-init drops the CIS baseline .rules files here.
			out, code := shInImage(
				"test -d /etc/audit/rules.d && ! test -L /etc/audit/rules.d && echo OK")
			Expect(code).To(Equal(0),
				"/etc/audit/rules.d must be a real directory, got: %s", out)
			Expect(out).To(ContainSubstring("OK"))
		})

		It("ships the auditd systemd unit", func() {
			out, code := shInImage(
				"cat /usr/lib/systemd/system/auditd.service")
			Expect(code).To(Equal(0),
				"auditd.service missing: %s", out)
			Expect(out).To(ContainSubstring("ExecStart="),
				"auditd.service missing ExecStart line")
		})

		It("ships libaudit and libauparse shared libraries", func() {
			out, code := shInImage(
				"ls /usr/lib/libaudit.so.* /usr/lib/libauparse.so.* 2>&1")
			Expect(code).To(Equal(0),
				"audit shared libraries missing: %s", out)
			Expect(out).To(ContainSubstring("libaudit.so."))
			Expect(out).To(ContainSubstring("libauparse.so."))
		})

		It("does NOT ship dropped upstream artifacts", func() {
			// The audit stage removes rule templates and its aclocal macros
			// to keep the image small (see Dockerfile audit stage). Guard
			// the deletion so a bump does not accidentally reintroduce them.
			out, code := shInImage(
				"! test -e /usr/share/audit-rules && ( ! test -d /usr/share/aclocal || ! find /usr/share/aclocal -maxdepth 1 -name '*audit*.m4' | grep -q . ) && echo OK")
			Expect(code).To(Equal(0),
				"dropped upstream artifacts reappeared: %s", out)
			Expect(out).To(ContainSubstring("OK"))
		})
	})

	Describe("PAM password quality and lockout", Label("pam", "full-image"), func() {
		BeforeEach(skipUnlessFullImage)

		It("ships pam_pwquality.so for CIS L1 5.4.1", func() {
			out, code := shInImage(
				"find /usr/lib/security /lib/security /lib64/security -name pam_pwquality.so 2>/dev/null | head -1")
			Expect(code).To(Equal(0), out)
			Expect(strings.TrimSpace(out)).ToNot(BeEmpty(),
				"pam_pwquality.so missing from PAM module directories: %s", out)
		})

		It("ships pam_faillock.so for CIS L1 5.4.2", func() {
			out, code := shInImage(
				"find /usr/lib/security /lib/security /lib64/security -name pam_faillock.so 2>/dev/null | head -1")
			Expect(code).To(Equal(0), out)
			Expect(strings.TrimSpace(out)).ToNot(BeEmpty(),
				"pam_faillock.so missing from PAM module directories: %s", out)
		})

		It("ships libpwquality and libcrack shared libraries", func() {
			out, code := shInImage(
				"ls /usr/lib/libpwquality.so.* /usr/lib/libcrack.so.* 2>&1")
			Expect(code).To(Equal(0),
				"libpwquality/libcrack shared libraries missing: %s", out)
			Expect(out).To(ContainSubstring("libpwquality.so."))
			Expect(out).To(ContainSubstring("libcrack.so."))
		})

		It("wires pam_pwquality into the password stack of system-auth", func() {
			out, code := shInImage("cat /etc/pam.d/system-auth")
			Expect(code).To(Equal(0), out)
			Expect(out).To(MatchRegexp(`(?m)^password\s+\S+\s+pam_pwquality\.so\s+.*\btry_first_pass\b`),
				"system-auth password stack missing pam_pwquality line: %s", out)
		})

		// systemd is built with -D pamconfdir=no, so it installs no PAM
		// files of its own. Without /etc/pam.d/systemd-run0, PAM falls back to
		// `other` (pam_deny) and every run0 call fails with status 224/PAM;
		// see kairos-io/kairos#5987.
		It("ships a PAM service for run0", func() {
			out, code := shInImage("cat /etc/pam.d/systemd-run0")
			Expect(code).To(Equal(0), "run0 needs /etc/pam.d/systemd-run0: %s", out)
			Expect(out).To(MatchRegexp(`(?m)^session\s+include\s+system-auth\b`),
				"systemd-run0 must set up a PAM session: %s", out)
		})

		It("ships the compiled cracklib dictionary", func() {
			out, code := shInImage(
				"ls /usr/share/cracklib/pw_dict.pwd* /usr/share/cracklib/pw_dict.pwi /usr/share/cracklib/pw_dict.hwm 2>&1")
			Expect(code).To(Equal(0),
				"compiled cracklib dictionary missing, pam_pwquality cannot check passwords: %s", out)
		})

		It("lets a non-root user change their own password", func() {
			// Piped input works for passwd here: it reads the current
			// password, then the new one twice. The new password is long
			// and random enough to pass the pwquality rules, so a failure
			// means the dictionary check itself is broken.
			out, code := shInImage(`useradd -M alice >/dev/null 2>&1 &&
echo 'alice:Initial-Pass-4821' | chpasswd 2>&1 &&
printf 'Initial-Pass-4821\nZq7!vLm2#Rt9xWp\nZq7!vLm2#Rt9xWp\n' | su alice -s /bin/sh -c passwd 2>&1`)
			Expect(code).To(Equal(0), "non-root passwd failed: %s", out)
			Expect(out).ToNot(ContainSubstring("error loading dictionary"))
			Expect(out).ToNot(ContainSubstring("BAD PASSWORD"))
			Expect(out).To(ContainSubstring("password updated successfully"))
		})

		It("lets a non-root user check their own password", func() {
			// Screen lockers run as the user, and pam_unix asks the
			// setuid unix_chkpwd helper to read /etc/shadow for them.
			// Without the setuid bit the helper exits 9
			// (PAM_AUTHINFO_UNAVAIL) and no locked screen can be unlocked.
			out, code := shInImage(`useradd -M bob >/dev/null 2>&1 &&
echo 'bob:Initial-Pass-4821' | chpasswd 2>&1 &&
su bob -s /bin/sh -c "printf 'Initial-Pass-4821\0' | /usr/sbin/unix_chkpwd bob nullok" 2>&1 &&
! su bob -s /bin/sh -c "printf 'Wrong-Pass-1234\0' | /usr/sbin/unix_chkpwd bob nullok" 2>&1`)
			Expect(code).To(Equal(0), "unix_chkpwd cannot check a non-root user's password: %s", out)
		})

		It("wires pam_faillock into the auth stack of system-auth", func() {
			out, code := shInImage("cat /etc/pam.d/system-auth")
			Expect(code).To(Equal(0), out)
			Expect(out).To(MatchRegexp(`(?m)^auth\s+\S+\s+pam_faillock\.so\s+preauth`),
				"system-auth auth stack missing pam_faillock preauth: %s", out)
			Expect(out).To(MatchRegexp(`(?m)^auth\s+\S+\s+pam_faillock\.so\s+authfail`),
				"system-auth auth stack missing pam_faillock authfail: %s", out)
			Expect(out).To(MatchRegexp(`(?m)^auth\s+\S+\s+pam_faillock\.so\s+authsucc`),
				"system-auth auth stack missing pam_faillock authsucc: %s", out)
		})
	})
})
