# frozen_string_literal: true

# Feeds sample staged diffs to parse_bumps in layers/scripts/autobumper-changelog.rb
# and checks the bumps it finds: ARG lines, docker-bake.hcl defaults, `uses:`
# lines and `..._IMAGE:` lines. Also checks the name target_matcher reads off a
# target.
#
#   ruby layers/tests/autobumper_changelog_test.rb

require "minitest/autorun"

require_relative "../scripts/autobumper-changelog"

class LayersAutobumperChangelogTest < Minitest::Test
  def bump(matcher, old, new)
    { "matcher" => matcher, "old_version" => old, "new_version" => new }
  end

  def test_dockerfile_arg_bumps
    diff = <<~DIFF
      --- a/fwupd/Dockerfile
      +++ b/fwupd/Dockerfile
      @@ -5 +5 @@
      -ARG FWUPD_VERSION=2.0.1
      +ARG FWUPD_VERSION=2.0.2
      @@ -9 +9 @@
      -ARG LIBJCAT_VERSION=0.2.3
      +ARG LIBJCAT_VERSION=0.2.3
    DIFF
    assert_equal [bump("FWUPD_VERSION", "2.0.1", "2.0.2")], parse_bumps(diff)
  end

  # drbd/Dockerfile pins the checksum of each tarball next to its version. The
  # bump is the version: the checksum that moves with it is not listed.
  def test_a_checksum_is_not_a_bump
    diff = <<~DIFF
      --- a/drbd/Dockerfile
      +++ b/drbd/Dockerfile
      @@ -25,2 +25,2 @@
      -ARG DRBD_VERSION=9.3.5
      -ARG DRBD_SHA256=9153b96feb3c9e47ad3de31c2eb0f8b5f6ae0486ff6fcad55a3738cb75831ea1
      +ARG DRBD_VERSION=9.3.6
      +ARG DRBD_SHA256=0000000000000000000000000000000000000000000000000000000000000000
    DIFF
    assert_equal [bump("DRBD_VERSION", "9.3.5", "9.3.6")], parse_bumps(diff)
  end

  def test_hcl_default_is_a_bump_only_for_a_manifest_variable
    diff = <<~DIFF
      --- a/docker-bake.hcl
      +++ b/docker-bake.hcl
      @@ -3 +3 @@
      -  default = "v0.6.6"
      +  default = "v0.6.7"
    DIFF
    assert_equal [bump("HADRON_VERSION", "v0.6.6", "v0.6.7")], parse_bumps(diff, "docker-bake.hcl" => "HADRON_VERSION")
    assert_equal [], parse_bumps(diff)
  end

  # A file with two bumped variables, with the one line of context a -U1 diff
  # carries: each default goes to the variable declared above it.
  def test_two_hcl_variables_stay_apart
    diff = <<~DIFF
      --- a/docker-bake.hcl
      +++ b/docker-bake.hcl
      @@ -12,3 +12,3 @@
       variable "HADRON_VERSION" {
      -  default = "v0.6.1"
      +  default = "v0.6.7"
       }
      @@ -20,3 +20,3 @@
       variable "ZFS_LINUX_MAXIMUM" {
      -  default = "7.2"
      +  default = "7.3"
       }
    DIFF
    assert_equal [bump("HADRON_VERSION", "v0.6.1", "v0.6.7"), bump("ZFS_LINUX_MAXIMUM", "7.2", "7.3")],
                 parse_bumps(diff, "docker-bake.hcl" => %w[HADRON_VERSION ZFS_LINUX_MAXIMUM])
  end

  def test_action_uses_lines
    diff = <<~DIFF
      --- a/.github/workflows/pages.yml
      +++ b/.github/workflows/pages.yml
      @@ -47 +47 @@
      -        uses: actions/checkout@v6
      +        uses: actions/checkout@v7
      @@ -75 +75 @@
      -      - uses: actions/deploy-pages@v4
      +      - uses: actions/deploy-pages@v5
    DIFF
    assert_equal [bump("actions/checkout", "v6", "v7"), bump("actions/deploy-pages", "v4", "v5")], parse_bumps(diff)
  end

  def test_image_lines
    diff = <<~DIFF
      --- a/../.github/workflows/layers.yml
      +++ b/../.github/workflows/layers.yml
      @@ -9 +9 @@
      -  AURORABOOT_IMAGE: quay.io/kairos/auroraboot:v0.30.0
      +  AURORABOOT_IMAGE: quay.io/kairos/auroraboot:v0.31.0
    DIFF
    assert_equal [bump("AURORABOOT_IMAGE", "v0.30.0", "v0.31.0")], parse_bumps(diff)
  end

  # The AuroraBoot pin moved from layers.yml to publishing.yaml, as `tool:`.
  def test_tool_lines
    diff = <<~DIFF
      --- a/publishing.yaml
      +++ b/publishing.yaml
      @@ -8 +8 @@
      -    tool: quay.io/kairos/auroraboot:v4.9.2
      +    tool: quay.io/kairos/auroraboot:v4.9.3
    DIFF
    assert_equal [bump("AURORABOOT_IMAGE", "v4.9.2", "v4.9.3")], parse_bumps(diff)
  end

  def test_display_names
    assert_equal "libgpg-error", display_name("LIBGPG_ERROR_VERSION")
    assert_equal "auroraboot", display_name("AURORABOOT_IMAGE")
    assert_equal "actions/checkout", display_name("actions/checkout")
  end

  # A file target rewriting an ARG line (open-vm-tools APORTS_VERSION) is
  # looked up by that ARG, like a dockerfile target.
  def test_target_matchers
    assert_equal "GLIB_VERSION",
                 target_matcher("kind" => "dockerfile", "spec" => { "instruction" => { "keyword" => "ARG", "matcher" => "GLIB_VERSION" } })
    assert_equal "HADRON_VERSION",
                 target_matcher("kind" => "hcl", "spec" => { "file" => "docker-bake.hcl", "path" => "variable.HADRON_VERSION.default" })
    assert_equal "APORTS_VERSION",
                 target_matcher("kind" => "file", "spec" => { "file" => "open-vm-tools/Dockerfile", "matchpattern" => "(?m)^ARG APORTS_VERSION=.*$" })
    assert_nil target_matcher("kind" => "file", "spec" => { "file" => "../.github/workflows/layers.yml", "matchpattern" => "AURORABOOT_IMAGE: .*" })
  end
end
