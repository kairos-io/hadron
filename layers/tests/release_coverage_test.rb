# frozen_string_literal: true

# Tests for layers/scripts/release-coverage.rb. docker is stubbed the way
# layer_matrix_test.rb stubs it: the bake output comes from fixture files and
# `imagetools inspect` answers from a directory of published images.
#
#   ruby layers/tests/release_coverage_test.rb

require "fileutils"
require "json"
require "minitest/autorun"
require "open3"
require "time"
require "tmpdir"

class ReleaseCoverageTest < Minitest::Test
  SCRIPT = File.expand_path("../scripts/release-coverage.rb", __dir__)

  DOCKER_STUB = <<~RUBY
    #!/usr/bin/env ruby
    if ARGV[0, 3] == %w[buildx imagetools inspect]
      file = File.join(ENV.fetch("PUBLISHED"), ARGV[3].tr("/", "_"))
      abort "not found" unless File.file?(file)
      print File.read(file)
      exit 0
    end
    warn "unexpected docker call: \#{ARGV.join(" ")}"
    exit 2
  RUBY

  # Hadron v0.9.0 ships kernel 7.3.9. drbd builds for it, zfs does not: its
  # range stops at 7.3.8, so bake prints no zfs target for 7.3.9.
  def setup
    @dir = Dir.mktmpdir("release-coverage")
    Dir.chdir(@dir) do
      FileUtils.mkdir_p(%w[bin published drbd zfs])
      File.write("drbd/Dockerfile", "ARG DRBD_VERSION=9.3.5\n")
      File.write("zfs/Dockerfile", "ARG ZFS_VERSION=2.4.5\n")
      File.write("bin/docker", DOCKER_STUB)
      File.chmod(0o755, "bin/docker")
      File.write("bake.json", JSON.generate("target" => {
        "drbd-k7-3-9" => {
          "context" => "drbd",
          "labels" => { "io.kairos.hadron.layer.kernel-version" => "7.3.9" },
          "platforms" => ["linux/amd64", "linux/arm64"],
          "tags" => ["ghcr.io/x/drbd:9.3.5-k7.3.9", "ghcr.io/x/drbd:9.3.5"]
        }
      }))
      File.write("variables.json", JSON.generate([
        { "name" => "KERNEL_LAYERS", "value" => JSON.generate("drbd" => "*", "zfs" => "<= 7.3.8") }
      ]))
    end
  end

  def teardown
    FileUtils.rm_rf(@dir)
  end

  def publish(ref, platforms: %w[linux/amd64 linux/arm64])
    image = platforms.to_h { |p| [p, { "config" => { "Labels" => {} } }] }
    File.write(File.join(@dir, "published", ref.tr("/", "_")), JSON.generate(image))
  end

  # Returns [stdout+stderr, status]. The release was published at noon on
  # 2026-12-01, and `hours` later is now.
  def coverage(hours:, args: %w[v0.9.0 7.3.9], env: {})
    env = {
      "PATH" => "#{File.join(@dir, "bin")}:#{ENV.fetch("PATH")}",
      "PUBLISHED" => File.join(@dir, "published"),
      "BAKE_PRINT_FILE" => "bake.json",
      "BAKE_VARIABLES_FILE" => "variables.json",
      "RELEASED_AT" => "2026-12-01T12:00:00Z",
      "NOW" => (Time.utc(2026, 12, 1, 12) + (hours * 3600)).iso8601,
      "GITHUB_OUTPUT" => nil
    }.merge(env)
    Open3.capture2e(env, "ruby", SCRIPT, *args, chdir: @dir)
  end

  def test_published_layer_covers_the_release
    publish("ghcr.io/x/drbd:9.3.5-k7.3.9")
    out, status = coverage(hours: 500)
    assert status.success?, out
    assert_includes out, "ghcr.io/x/drbd:9.3.5-k7.3.9 is published"
    refute_match(/^::error/, out)
  end

  # The pull request that adds the kernel takes a person to merge it, so a
  # release that is a few hours old is reported and not failed.
  def test_missing_layer_is_only_reported_inside_the_grace_time
    out, status = coverage(hours: 23)
    assert status.success?, out
    assert_match(/^::notice title=The layers for Hadron v0\.9\.0 are not published yet::/, out)
    assert_includes out, "ghcr.io/x/drbd:9.3.5-k7.3.9"
    assert_includes out, "This check fails after 24 hours."
  end

  def test_missing_layer_fails_after_the_grace_time
    out, status = coverage(hours: 25)
    refute status.success?, out
    assert_match(/^::error title=Hadron v0\.9\.0 has no kernel-module layers::/, out)
    assert_includes out, "these are not published: ghcr.io/x/drbd:9.3.5-k7.3.9"
    assert_includes out, "branch layers-kernel-7.3.9"
  end

  # layers-release.yml posts slack_text to Slack. It is written only when the
  # check fails because a layer is missing.
  def test_slack_text_is_written_when_the_check_fails
    output = File.join(@dir, "output")
    out, status = coverage(hours: 25, env: { "GITHUB_OUTPUT" => output })
    refute status.success?, out
    assert_equal "slack_text=Hadron `v0.9.0` came out 25 hours ago and these layers are still not published for its " \
                 "kernel 7.3.9: drbd. The pull request that adds the kernel needs an approval and a merge. " \
                 "If it is merged, its layers build on main needs a look.\n", File.read(output)
  end

  def test_slack_text_is_not_written_when_the_check_passes
    output = File.join(@dir, "output")
    out, status = coverage(hours: 23, env: { "GITHUB_OUTPUT" => output })
    assert status.success?, out
    publish("ghcr.io/x/drbd:9.3.5-k7.3.9")
    out, status = coverage(hours: 500, env: { "GITHUB_OUTPUT" => output })
    assert status.success?, out
    out, status = coverage(hours: 1, args: %w[v0.9.0], env: { "GITHUB_OUTPUT" => output })
    refute status.success?, out
    refute File.exist?(output), "slack_text was written by a run that found no layer late"
  end

  def test_grace_time_is_configurable
    out, status = coverage(hours: 5, env: { "GRACE_HOURS" => "4" })
    refute status.success?, out
  end

  # One architecture is not a published layer: the tag has to serve both.
  def test_layer_published_for_one_architecture_is_missing
    publish("ghcr.io/x/drbd:9.3.5-k7.3.9", platforms: %w[linux/amd64])
    out, status = coverage(hours: 25)
    refute status.success?, out
  end

  # zfs does not build for 7.3.9 until OpenZFS supports it. That is a warning,
  # with or without drbd, and never the reason the check fails.
  def test_layer_outside_its_kernel_range_is_a_warning
    publish("ghcr.io/x/drbd:9.3.5-k7.3.9")
    out, status = coverage(hours: 500)
    assert status.success?, out
    assert_match(/^::warning title=zfs has no build for Hadron v0\.9\.0::zfs 2\.4\.5 is not built for kernel 7\.3\.9/, out)
  end

  def test_bad_arguments_are_refused
    out, status = coverage(hours: 1, args: %w[main 7.3.9])
    refute status.success?
    assert_includes out, "is not a release tag vX.Y.Z"
    out, status = coverage(hours: 1, args: %w[v0.9.0])
    refute status.success?
    assert_includes out, "usage:"
  end
end
