# frozen_string_literal: true

# Tests for layers/scripts/canary-gaps.rb. The bake output comes from fixture
# files, as in release_coverage_test.rb, so this runs anywhere ruby does.
#
#   ruby layers/tests/canary_gaps_test.rb

require "fileutils"
require "json"
require "minitest/autorun"
require "open3"
require "tmpdir"

class CanaryGapsTest < Minitest::Test
  SCRIPT = File.expand_path("../scripts/canary-gaps.rb", __dir__)

  # Main ships kernel 7.4.0. drbd builds for it, zfs does not: its range stops
  # at 7.3.x, so bake prints no zfs target for 7.4.0.
  def setup
    @dir = Dir.mktmpdir("canary-gaps")
    Dir.chdir(@dir) do
      FileUtils.mkdir_p(%w[drbd zfs])
      File.write("drbd/Dockerfile", "ARG DRBD_VERSION=9.3.5\n")
      File.write("zfs/Dockerfile", "ARG ZFS_VERSION=2.4.5\n")
      write_bake("drbd-k7-4-0" => "drbd")
      write_variables("drbd" => "*", "zfs" => "<= 7.3.x")
    end
  end

  def teardown
    FileUtils.rm_rf(@dir)
  end

  def write_bake(targets)
    File.write(File.join(@dir, "bake.json"), JSON.generate("target" => targets.to_h do |name, layer|
      [name, { "context" => layer, "labels" => { "io.kairos.hadron.layer.kernel-version" => "7.4.0" } }]
    end))
  end

  def write_variables(layers)
    File.write(File.join(@dir, "variables.json"),
               JSON.generate([{ "name" => "KERNEL_LAYERS", "value" => JSON.generate(layers) }]))
  end

  def gaps(args: %w[main 7.4.0], output: nil)
    env = { "BAKE_PRINT_FILE" => "bake.json", "BAKE_VARIABLES_FILE" => "variables.json", "GITHUB_OUTPUT" => output }
    Open3.capture2e(env, "ruby", SCRIPT, *args, chdir: @dir)
  end

  def test_a_layer_without_a_build_is_a_warning_and_a_slack_text
    output = File.join(@dir, "output")
    out, status = gaps(output: output)
    assert status.success?, out
    assert_match(/^::warning title=zfs has no build for kernel 7\.4\.0::zfs is not built for kernel 7\.4\.0: it is outside the kernel range "<= 7\.3\.x"/, out)
    refute_match(/drbd has no build/, out)
    text = File.read(output)
    assert_match(/\Aslack_text=Kernel 7\.4\.0 of the Hadron main build is outside the kernel range of zfs/, text)
    assert_includes text, "would ship without zfs"
  end

  def test_every_layer_built_says_nothing_to_slack
    write_bake("drbd-k7-4-0" => "drbd", "zfs-k7-4-0" => "zfs")
    output = File.join(@dir, "output")
    out, status = gaps(output: output)
    assert status.success?, out
    assert_includes out, "Every kernel-module layer has a build for kernel 7.4.0."
    refute_match(/^::warning/, out)
    refute File.exist?(output), "slack_text was written although every layer builds"
  end

  def test_every_layer_left_out_is_named
    write_bake({})
    output = File.join(@dir, "output")
    _, status = gaps(output: output)
    assert status.success?
    assert_includes File.read(output), "of drbd, zfs"
  end

  def test_a_two_part_kernel_is_written_with_three
    output = File.join(@dir, "output")
    out, status = gaps(args: %w[main 7.4], output: output)
    assert status.success?, out
    assert_match(/^::warning title=zfs has no build for kernel 7\.4\.0::/, out)
    assert_match(/\Aslack_text=Kernel 7\.4\.0 of the Hadron main build/, File.read(output))
  end

  def test_a_bad_kernel_is_refused
    out, status = gaps(args: %w[main seven])
    refute status.success?
    assert_match(/is not a kernel version/, out)
  end
end
