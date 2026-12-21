# frozen_string_literal: true

# Tests for layers/scripts/kernels.rb and the kernels.yaml it keeps.
#
#   ruby layers/tests/kernels_test.rb

require "fileutils"
require "json"
require "minitest/autorun"
require "open3"
require "tmpdir"
require "yaml"

require_relative "../scripts/kernels"

class KernelsTest < Minitest::Test
  SCRIPT = File.expand_path("../scripts/kernels.rb", __dir__)
  LAYERS = File.expand_path("..", __dir__)

  def setup
    @dir = Dir.mktmpdir("kernels")
  end

  def teardown
    FileUtils.rm_rf(@dir)
  end

  def list(*pairs)
    pairs.map { |hadron, kernel| { "hadron" => hadron, "kernel" => kernel } }
  end

  def script(*args, env: {})
    Open3.capture2e({ "GITHUB_OUTPUT" => nil }.merge(env), "ruby", SCRIPT, *args, chdir: @dir)
  end

  def kernels_in(file = File.join(@dir, "kernels.yaml"))
    YAML.safe_load_file(file).map { |e| e["kernel"] }
  end

  # The committed file is what CI builds from, so it must pass the same checks.
  def test_committed_kernels_yaml_is_valid
    committed = load_kernels(File.join(LAYERS, "kernels.yaml"))
    refute_empty committed
    assert_operator committed.count { |e| !e["pinned"] }, :<=, MAX_KERNELS
  end

  def test_new_kernel_is_prepended_and_the_oldest_dropped
    l = list(%w[v0.8.1 7.3.8], %w[v0.8.0 7.3.7], %w[v0.7.1 7.3.6], %w[v0.7.0 7.3.5])
    changed, = add_kernel(l, "v0.8.2", "7.3.9")
    assert changed
    assert_equal list(%w[v0.8.2 7.3.9], %w[v0.8.1 7.3.8], %w[v0.8.0 7.3.7], %w[v0.7.1 7.3.6]), l
  end

  # Same kernel as the release before: nothing to rebuild, the file stays.
  def test_same_kernel_as_the_previous_release_changes_nothing
    l = list(%w[v0.8.1 7.3.8], %w[v0.8.0 7.3.7])
    changed, message = add_kernel(l, "v0.8.2", "7.3.8")
    refute changed
    assert_match(/nothing to rebuild/, message)
    assert_equal list(%w[v0.8.1 7.3.8], %w[v0.8.0 7.3.7]), l
  end

  # A release that goes back to an older kernel: that kernel is listed once,
  # under the newest release that shipped it.
  def test_older_kernel_moves_to_the_top_once
    l = list(%w[v0.8.1 7.3.8], %w[v0.8.0 7.3.7], %w[v0.7.1 7.3.6])
    changed, = add_kernel(l, "v0.8.2", "7.3.7")
    assert changed
    assert_equal list(%w[v0.8.2 7.3.7], %w[v0.8.1 7.3.8], %w[v0.7.1 7.3.6]), l
  end

  # A pinned entry is the Hadron release a published Kairos image is built on:
  # it does not count against MAX_KERNELS and the oldest drop skips it.
  def test_a_pinned_kernel_is_never_dropped
    l = [{ "hadron" => "v0.8.1", "kernel" => "7.3.8" }, { "hadron" => "v0.8.0", "kernel" => "7.3.7" },
         { "hadron" => "v0.7.1", "kernel" => "7.3.6" }, { "hadron" => "v0.7.0", "kernel" => "7.3.5" },
         { "hadron" => "v0.6.3", "kernel" => "7.3.0", "pinned" => true }]
    changed, = add_kernel(l, "v0.8.2", "7.3.9")
    assert changed
    assert_equal %w[7.3.9 7.3.8 7.3.7 7.3.6 7.3.0], l.map { |e| e["kernel"] }
    assert_equal true, l.last["pinned"]
  end

  def test_a_pinned_kernel_shipped_again_keeps_its_pin
    l = [{ "hadron" => "v0.8.1", "kernel" => "7.3.8" }, { "hadron" => "v0.6.3", "kernel" => "7.3.0", "pinned" => true }]
    changed, = add_kernel(l, "v0.8.2", "7.3.0")
    assert changed
    assert_equal [{ "hadron" => "v0.8.2", "kernel" => "7.3.0", "pinned" => true }, { "hadron" => "v0.8.1", "kernel" => "7.3.8" }], l
  end

  def test_pinned_is_read_written_and_checked
    File.write(File.join(@dir, "kernels.yaml"), "- hadron: v0.8.1\n  kernel: 7.3.8\n- hadron: v0.6.3\n  kernel: 7.3.0\n  pinned: true\n")
    out, status = script("add", "v0.9.0", "7.4.1")
    assert status.success?, out
    assert_includes File.read(File.join(@dir, "kernels.yaml")), "- hadron: v0.6.3\n  kernel: 7.3.0\n  pinned: true\n"
    File.write(File.join(@dir, "kernels.yaml"), "- hadron: v0.8.1\n  kernel: 7.3.8\n  pinned: false\n")
    _, status = script("add", "v0.9.0", "7.4.1")
    refute status.success?
  end

  def test_committed_kernels_yaml_pins_the_hadron_kairos_ships
    pinned = load_kernels(File.join(LAYERS, "kernels.yaml")).select { |e| e["pinned"] }
    refute_empty pinned
  end

  def test_backport_release_is_left_alone
    l = list(%w[v0.8.1 7.3.8])
    changed, message = add_kernel(l, "v0.7.2", "7.3.6")
    refute changed
    assert_match(/not newer than v0\.8\.1/, message)
  end

  def test_two_part_kernel_is_padded
    l = list(%w[v0.8.1 7.3.8])
    add_kernel(l, "v0.9.0", "7.4")
    assert_equal "7.4.0", l.first["kernel"]
  end

  def test_first_kernel_of_an_empty_list
    l = []
    changed, = add_kernel(l, "v0.9.0", "7.4.1")
    assert changed
    assert_equal list(%w[v0.9.0 7.4.1]), l
  end

  def test_add_rewrites_the_file_and_reports_to_github_output
    File.write(File.join(@dir, "kernels.yaml"), "- hadron: v0.8.1\n  kernel: 7.3.8\n")
    output = File.join(@dir, "out")
    out, status = script("add", "v0.9.0", "7.4.1", env: { "GITHUB_OUTPUT" => output })
    assert status.success?, out
    assert_equal %w[7.4.1 7.3.8], kernels_in
    assert_equal "changed=true\n", File.read(output)
    assert File.read(File.join(@dir, "kernels.yaml")).start_with?("# The kernels"), "the header comment is kept"

    before = File.read(File.join(@dir, "kernels.yaml"))
    out, status = script("add", "v0.9.1", "7.4.1", env: { "GITHUB_OUTPUT" => output })
    assert status.success?, out
    assert_equal before, File.read(File.join(@dir, "kernels.yaml"))
    assert_equal "changed=true\nchanged=false\n", File.read(output)
  end

  def test_add_refuses_a_bad_tag_or_kernel
    File.write(File.join(@dir, "kernels.yaml"), "[]\n")
    _, status = script("add", "v0.9.0-rc1", "7.4.1")
    refute status.success?
    _, status = script("add", "v0.9.0", "latest")
    refute status.success?
  end

  def test_override_is_bake_json
    File.write(File.join(@dir, "kernels.yaml"), "- {hadron: v0.8.1, kernel: 7.3.8}\n- {hadron: v0.8.0, kernel: 7.3.7}\n")
    out, status = script("override")
    assert status.success?, out
    assert_equal({ "variable" => { "KERNELS" => { "default" => [
                   { "version" => "7.3.8", "hadron" => "v0.8.1" },
                   { "version" => "7.3.7", "hadron" => "v0.8.0" }
                 ] } } },
                 JSON.parse(File.read(File.join(@dir, "docker-bake.override.json"))))
  end

  # The canary builds the kernel of the Hadron main build, which no release
  # has shipped yet, with the main tags of the toolchain and the base image.
  def test_canary_writes_a_main_override_for_a_kernel_no_release_has
    File.write(File.join(@dir, "kernels.yaml"), "- {hadron: v0.8.1, kernel: 7.3.8}\n")
    output = File.join(@dir, "out")
    out, status = script("canary", "7.3.9", env: { "GITHUB_OUTPUT" => output })
    assert status.success?, out
    assert_equal "needed=true\n", File.read(output)
    assert_equal({ "variable" => { "KERNELS" => { "default" => [{ "version" => "7.3.9", "hadron" => "main" }] } } },
                 JSON.parse(File.read(File.join(@dir, "docker-bake.override.json"))))
  end

  def test_canary_is_not_needed_for_a_kernel_the_layers_are_built_for
    File.write(File.join(@dir, "kernels.yaml"), "- {hadron: v0.8.1, kernel: 7.3.8}\n- {hadron: v0.8.0, kernel: 7.3.7}\n")
    output = File.join(@dir, "out")
    ["7.3.8", "7.3.7"].each do |kernel|
      out, status = script("canary", kernel, env: { "GITHUB_OUTPUT" => output })
      assert status.success?, out
      assert_match(/the layers are built for it already/, out)
    end
    assert_equal "needed=false\nneeded=false\n", File.read(output)
  end

  def test_canary_refuses_a_bad_kernel
    File.write(File.join(@dir, "kernels.yaml"), "- {hadron: v0.8.1, kernel: 7.3.8}\n")
    _, status = script("canary", "latest")
    refute status.success?
  end

  def test_invalid_files_are_refused
    {
      "a list" => "hadron: v0.8.1\n",
      "exactly the keys" => "- {hadron: v0.8.1, kernel: 7.3.8, extra: 1}\n",
      "kernel version" => "- {hadron: v0.8.1, kernel: 7.3}\n",
      "a kernel twice" => "- {hadron: v0.8.1, kernel: 7.3.8}\n- {hadron: v0.8.0, kernel: 7.3.8}\n",
      "newest Hadron release first" => "- {hadron: v0.8.0, kernel: 7.3.7}\n- {hadron: v0.8.1, kernel: 7.3.8}\n",
      "at most 4" => (1..5).map { |i| "- {hadron: v0.9.#{9 - i}, kernel: 7.4.#{9 - i}}\n" }.join
    }.each do |want, content|
      File.write(File.join(@dir, "kernels.yaml"), content)
      out, status = script("override")
      refute status.success?, "accepted a file that is not #{want}"
      assert_match(/#{want}/, out)
    end
  end
end
