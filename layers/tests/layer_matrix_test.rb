# frozen_string_literal: true

# Tests for layers/scripts/layer-matrix.rb. docker is stubbed: the bake output
# comes from fixture files and `imagetools inspect` answers from a directory
# of published images, so this runs anywhere ruby does.
#
#   ruby layers/tests/layer_matrix_test.rb

require "fileutils"
require "json"
require "minitest/autorun"
require "open3"
require "tmpdir"

class LayerMatrixTest < Minitest::Test
  SCRIPT = File.expand_path("../scripts/layer-matrix.rb", __dir__)

  # Answers `docker buildx imagetools inspect <ref>` from $PUBLISHED/<ref with
  # slashes as underscores>. A missing file is an image that does not exist.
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

  def setup
    @dir = Dir.mktmpdir("layer-matrix")
    Dir.chdir(@dir) do
      FileUtils.mkdir_p(%w[bin published git drbd zfs])
      File.write("git/Dockerfile", "ARG HADRON_TOOLCHAIN_VERSION=v0.8.1\nARG GIT_VERSION=2.52.0\n")
      File.write("drbd/Dockerfile", "ARG HADRON_TOOLCHAIN_VERSION=v0.6.6\nFROM scratch\nARG DRBD_VERSION=9.3.5\n")
      File.write("zfs/Dockerfile", "ARG ZFS_VERSION=2.4.5\nARG HADRON_VERSION=v0.8.1\n")
      File.write("runners.yaml", <<~YAML)
        light: {amd64: small-x86, arm64: small-arm}
        heavy: {amd64: big-x86, arm64: big-arm}
        heavy_layers: [zfs]
      YAML
      File.write("publishing.yaml", "publishing:\n  sysext:\n    skip: [git]\n    tool: quay.io/x/auroraboot:v1\n")
      File.write("kernels.yaml", "- {hadron: v0.8.1, kernel: 7.3.8}\n- {hadron: v0.8.0, kernel: 7.3.7}\n")
      File.write("bin/docker", DOCKER_STUB)
      File.chmod(0o755, "bin/docker")
      targets = { "git" => { "context" => "git", "tags" => ["ghcr.io/x/git:latest"] } }
      [%w[drbd 7.3.8 v0.8.1], %w[drbd 7.3.7 v0.8.0], %w[zfs 7.3.7 v0.8.0]].each do |layer, kernel, hadron|
        targets["#{layer}-k#{kernel.tr(".", "-")}"] = {
          "context" => layer,
          "args" => { "HADRON_TOOLCHAIN_VERSION" => hadron, "KERNEL_VERSION" => kernel },
          "labels" => { "io.kairos.hadron.layer.kernel-version" => kernel },
          "platforms" => ["linux/amd64", "linux/arm64"],
          "tags" => ["ghcr.io/x/#{layer}:latest-k#{kernel}"]
        }
      end
      File.write("bake.json", JSON.generate("target" => targets))
      write_variables("variables.json", "drbd" => "*", "zfs" => "<= 7.3.7")
    end
  end

  def teardown
    FileUtils.rm_rf(@dir)
  end

  def write_variables(file, kernel_layers)
    File.write(File.join(@dir, file), JSON.generate([
      { "name" => "KERNEL_LAYERS", "value" => JSON.generate(kernel_layers) }
    ]))
  end

  # Runs the script in the fixture directory. Returns [stdout+stderr, status,
  # outputs] where outputs maps each name=value line to its parsed JSON.
  def matrix(env = {})
    env = {
      "PATH" => "#{@dir}/bin:#{ENV.fetch("PATH")}",
      "PUBLISHED" => "#{@dir}/published",
      "BAKE_PRINT_FILE" => "#{@dir}/bake.json",
      "BAKE_VARIABLES_FILE" => "#{@dir}/variables.json",
      "GITHUB_OUTPUT" => nil,
      "REBUILD" => nil
    }.merge(env)
    out, status = Open3.capture2e(env, "ruby", SCRIPT, chdir: @dir)
    outputs = out.lines.filter_map do |line|
      name, value = line.chomp.split("=", 2)
      [name, JSON.parse(value)] if %w[build_matrix merge_matrix sysext_skip_layers].include?(name)
    end.to_h
    [out, status, outputs]
  end

  def publish(ref, recipe, platforms: %w[linux/amd64 linux/arm64], signer: nil)
    labels = { "io.kairos.hadron.layer.recipe" => recipe }
    labels["io.kairos.hadron.layer.module-signer"] = signer if signer
    image = platforms.to_h { |p| [p, { "config" => { "Labels" => labels } }] }
    File.write(File.join(@dir, "published", ref.tr("/", "_")), JSON.generate(image))
  end

  # Rewrites the bake fixture the way bake prints the kernel builds when
  # MODULE_SIGNING_CERT_FPR is set to fingerprint, or is empty.
  def sign_with(fingerprint)
    file = File.join(@dir, "bake.json")
    bake = JSON.parse(File.read(file))
    bake.fetch("target").each_value do |t|
      next unless t.dig("labels", "io.kairos.hadron.layer.kernel-version")

      t["args"]["MODULE_SIGNING_CERT_FPR"] = fingerprint
      t["labels"]["io.kairos.hadron.layer.module-signer"] = fingerprint.empty? ? "none" : fingerprint
    end
    File.write(file, JSON.generate(bake))
  end

  def recipe_of(build, id)
    build.find { |j| j["id"] == id }.fetch("recipe")
  end

  # Nothing published yet: every kernel build is built, the newest kernel of
  # each layer carries the plain tag, and the kernel zfs does not support is a
  # warning, not a build.
  def test_unpublished_kernel_builds_are_built_and_tagged
    out, status, o = matrix
    assert status.success?, out
    build = o.fetch("build_matrix")
    assert_equal 8, build.length, "git, drbd x2, zfs x1, two arches each"

    drbd = build.select { |j| j["id"] == "drbd-k7.3.8" && j["arch"] == "arm64" }
    assert_equal 1, drbd.length
    assert_equal({ "target" => "drbd-k7-3-8", "tag" => "9.3.5-k7.3.8", "alias" => true, "runner" => "small-arm" },
                 drbd.first.slice("target", "tag", "alias", "runner"))
    assert_equal 16, drbd.first["recipe"].length

    older = build.select { |j| j["id"] == "drbd-k7.3.7" }
    assert(older.all? { |j| j["alias"] == false && j["tag"] == "9.3.5-k7.3.7" }, "drbd 7.3.7 must not take the plain tag")

    zfs = build.select { |j| j["id"] == "zfs-k7.3.7" }
    assert(zfs.all? { |j| j["alias"] && %w[big-x86 big-arm].include?(j["runner"]) },
           "zfs 7.3.7 is its newest kernel, so it takes the plain tag, on the heavy runners")

    git = build.select { |j| j["id"] == "git" }
    assert(git.all? { |j| j["kernel"] == "" && j["tag"] == "2.52.0" && j["recipe"].length == 16 },
           "git is built, tagged with its version, and carries its recipe")

    assert_match(/^::warning title=zfs skips kernel 7\.3\.8::/, out)
    assert_equal 4, o.fetch("merge_matrix").count { |j| j["build"] }
    assert_equal ["git"], o.fetch("sysext_skip_layers")
  end

  # Publish drbd 7.3.8 and 7.3.7 from the current recipe: neither is built
  # again, and only the newest is merged, to set the plain tag again.
  def test_published_kernel_builds_are_skipped
    _, _, o = matrix
    build = o.fetch("build_matrix")
    publish("ghcr.io/x/drbd:9.3.5-k7.3.8", recipe_of(build, "drbd-k7.3.8"))
    publish("ghcr.io/x/drbd:9.3.5-k7.3.7", recipe_of(build, "drbd-k7.3.7"))

    out, status, o = matrix
    assert status.success?, out
    assert_empty o.fetch("build_matrix").select { |j| j["layer"] == "drbd" }, "published drbd builds were rebuilt"
    assert_equal [{ "id" => "drbd-k7.3.8", "layer" => "drbd", "version" => "9.3.5", "kernel" => "7.3.8",
                    "tag" => "9.3.5-k7.3.8", "alias" => true, "build" => false, "arches" => 2, "archs" => "amd64 arm64" }],
                 o.fetch("merge_matrix").select { |j| j["layer"] == "drbd" }
    assert_match(/^::notice title=drbd 9\.3\.5-k7\.3\.7 is up to date::/, out)
  end

  # A change to the layer changes the recipe, so every kernel is rebuilt even
  # though the tags exist.
  def test_changed_recipe_rebuilds_every_kernel
    _, _, o = matrix
    build = o.fetch("build_matrix")
    publish("ghcr.io/x/drbd:9.3.5-k7.3.8", recipe_of(build, "drbd-k7.3.8"))
    publish("ghcr.io/x/drbd:9.3.5-k7.3.7", recipe_of(build, "drbd-k7.3.7"))
    File.write(File.join(@dir, "drbd/Dockerfile"), "# a fix\n", mode: "a")

    _, _, o = matrix
    assert_equal 4, o.fetch("build_matrix").count { |j| j["layer"] == "drbd" }
  end

  # A layer without kernel modules is skipped the same way: published for both
  # architectures from the current recipe, it is not built and not merged.
  def test_published_plain_layer_is_skipped
    _, _, o = matrix
    publish("ghcr.io/x/git:2.52.0", recipe_of(o.fetch("build_matrix"), "git"))

    out, status, o = matrix
    assert status.success?, out
    assert_empty o.fetch("build_matrix").select { |j| j["layer"] == "git" }, "a published git was rebuilt"
    assert_empty o.fetch("merge_matrix").select { |j| j["layer"] == "git" }
    assert_equal 6, o.fetch("build_matrix").length, "the kernel-module layers are still built"
    assert_match(/^::notice title=git 2\.52\.0 is up to date::/, out)
  end

  # A change to the layer directory changes the recipe, so the published image
  # is built again.
  def test_changed_plain_layer_is_rebuilt
    _, _, o = matrix
    publish("ghcr.io/x/git:2.52.0", recipe_of(o.fetch("build_matrix"), "git"))
    File.write(File.join(@dir, "git/Dockerfile"), "# a fix\n", mode: "a")

    _, _, o = matrix
    assert_equal 2, o.fetch("build_matrix").count { |j| j["layer"] == "git" }
    assert_equal 1, o.fetch("merge_matrix").count { |j| j["layer"] == "git" && j["build"] }
  end

  # An image published before the recipe label existed has none, so it is built
  # once more, and a later run finds the label and leaves it alone.
  def test_plain_layer_published_without_a_recipe_label_is_rebuilt
    image = { "linux/amd64" => { "config" => { "Labels" => {} } }, "linux/arm64" => { "config" => { "Labels" => {} } } }
    File.write(File.join(@dir, "published", "ghcr.io_x_git:2.52.0"), JSON.generate(image))

    _, _, o = matrix
    assert_equal 2, o.fetch("build_matrix").count { |j| j["layer"] == "git" }
  end

  # An image for one architecture only is incomplete.
  def test_plain_layer_published_for_one_architecture_is_rebuilt
    _, _, o = matrix
    publish("ghcr.io/x/git:2.52.0", recipe_of(o.fetch("build_matrix"), "git"), platforms: %w[linux/amd64])

    _, _, o = matrix
    assert_equal 2, o.fetch("build_matrix").count { |j| j["layer"] == "git" }
  end

  # A layer directory with no bake target cannot be built: say so, rather than
  # fail on a missing key.
  def test_layer_without_a_bake_target_is_refused
    FileUtils.mkdir_p(File.join(@dir, "htop"))
    File.write(File.join(@dir, "htop/Dockerfile"), "ARG HTOP_VERSION=3.4.1\n")
    out, status, = matrix
    refute status.success?
    assert_match(/no target named htop/, out)
  end

  # A release that goes back to an older kernel puts that kernel first in
  # kernels.yaml. The plain tag is for whoever runs the newest Hadron release,
  # so it follows the first entry of the file, not the highest kernel version,
  # and it is the same build docker-bake.hcl gives the plain tag to.
  def test_plain_tag_follows_the_newest_release_not_the_highest_kernel
    File.write(File.join(@dir, "kernels.yaml"), "- {hadron: v0.8.2, kernel: 7.3.7}\n- {hadron: v0.8.1, kernel: 7.3.8}\n")
    out, status, o = matrix
    assert status.success?, out
    aliases = o.fetch("build_matrix").select { |j| j["layer"] == "drbd" }.to_h { |j| [j["kernel"], j["alias"]] }
    assert_equal({ "7.3.7" => true, "7.3.8" => false }, aliases)
    merged = o.fetch("merge_matrix").select { |j| j["layer"] == "drbd" }.to_h { |j| [j["kernel"], j["alias"]] }
    assert_equal({ "7.3.7" => true, "7.3.8" => false }, merged)
  end

  # The signing key is not in the recipe: a pull request signs with the CI key
  # and main with the release key, and both must find the same published build.
  def test_signing_key_is_not_part_of_the_recipe
    sign_with("")
    _, _, o = matrix
    unsigned = recipe_of(o.fetch("build_matrix"), "drbd-k7.3.8")
    sign_with("ab" * 32)
    _, _, o = matrix
    assert_equal unsigned, recipe_of(o.fetch("build_matrix"), "drbd-k7.3.8")
  end

  # A build published under another key is left alone. A kernel trusts the key
  # its own release was signed with, so after a change of the release key the
  # builds for the older kernels must stay as they are.
  def test_build_published_under_another_key_is_not_rebuilt
    sign_with("ab" * 32)
    _, _, o = matrix
    build = o.fetch("build_matrix")
    publish("ghcr.io/x/drbd:9.3.5-k7.3.8", recipe_of(build, "drbd-k7.3.8"), signer: "ab" * 32)
    publish("ghcr.io/x/drbd:9.3.5-k7.3.7", recipe_of(build, "drbd-k7.3.7"), signer: "cd" * 32)

    _, _, o = matrix
    assert_empty o.fetch("build_matrix").select { |j| j["layer"] == "drbd" }
  end

  # An image published for one architecture only is incomplete and rebuilt.
  def test_incomplete_image_is_rebuilt
    _, _, o = matrix
    publish("ghcr.io/x/zfs:2.4.5-k7.3.7", recipe_of(o.fetch("build_matrix"), "zfs-k7.3.7"), platforms: %w[linux/amd64])

    _, _, o = matrix
    assert_equal 2, o.fetch("build_matrix").count { |j| j["layer"] == "zfs" }
  end

  def test_rebuild_forces_every_build
    _, _, o = matrix
    build = o.fetch("build_matrix")
    publish("ghcr.io/x/drbd:9.3.5-k7.3.8", recipe_of(build, "drbd-k7.3.8"))
    publish("ghcr.io/x/git:2.52.0", recipe_of(build, "git"))

    _, _, o = matrix("REBUILD" => "true")
    assert_equal 8, o.fetch("build_matrix").length
  end

  def test_outputs_are_appended_to_github_output
    file = File.join(@dir, "github-output")
    _, status, = matrix("GITHUB_OUTPUT" => file)
    assert status.success?
    assert_equal %w[build_matrix merge_matrix sysext_skip_layers auroraboot_image], File.readlines(file).map { |l| l.split("=", 2).first }
  end

  # The opt-in is KERNEL_LAYERS alone: a kernel-labelled target outside it, or
  # a name in it with no layer directory, is refused.
  def test_kernel_target_outside_kernel_layers_is_refused
    write_variables("variables-nodrbd.json", "zfs" => "<= 7.3.7")
    out, status, = matrix("BAKE_VARIABLES_FILE" => "#{@dir}/variables-nodrbd.json")
    refute status.success?
    assert_match(/not in KERNEL_LAYERS/, out)
  end

  def test_kernel_layers_naming_a_missing_layer_is_refused
    FileUtils.rm_rf(File.join(@dir, "drbd"))
    out, status, = matrix
    refute status.success?
    assert_match(/names a layer that does not exist: drbd/, out)
  end

  def test_empty_kernel_list_is_refused
    File.write(File.join(@dir, "kernels.yaml"), "[]\n")
    out, status, = matrix
    refute status.success?
    assert_match(/kernels.yaml lists no kernel/, out)
  end

  # The warning names the release of the skipped kernel, read from
  # kernels.yaml, not from bake.
  def test_kernel_list_comes_from_kernels_yaml
    File.write(File.join(@dir, "kernels.yaml"), "- {hadron: v0.9.0, kernel: 7.4.1}\n- {hadron: v0.8.1, kernel: 7.3.8}\n")
    out, status, = matrix
    assert status.success?, out
    assert_match(/^::warning title=drbd skips kernel 7\.4\.1::.*\(Hadron v0\.9\.0\)/, out)
  end

  # The sysexts are made from the images by the AuroraBoot of publishing.yaml,
  # so a new AuroraBoot is a new recipe for every layer that gets a sysext. A
  # layer without one (git here) is not affected.
  def test_new_sysext_tool_rebuilds_the_layers_with_a_sysext
    _, _, o = matrix
    build = o.fetch("build_matrix")
    publish("ghcr.io/x/git:2.52.0", recipe_of(build, "git"))
    publish("ghcr.io/x/drbd:9.3.5-k7.3.8", recipe_of(build, "drbd-k7.3.8"))
    publish("ghcr.io/x/drbd:9.3.5-k7.3.7", recipe_of(build, "drbd-k7.3.7"))
    File.write(File.join(@dir, "publishing.yaml"),
               "publishing:\n  sysext:\n    skip: [git]\n    tool: quay.io/x/auroraboot:v2\n")

    _, _, o = matrix
    assert_empty o.fetch("build_matrix").select { |j| j["layer"] == "git" }, "git has no sysext and was rebuilt"
    assert_equal 4, o.fetch("build_matrix").count { |j| j["layer"] == "drbd" }
  end

  def test_the_sysext_tool_is_an_output
    File.write(File.join(@dir, "output"), "")
    out, status, = matrix("GITHUB_OUTPUT" => File.join(@dir, "output"))
    assert status.success?, out
    assert_includes File.read(File.join(@dir, "output")), "auroraboot_image=quay.io/x/auroraboot:v1\n"
  end

  def test_sysext_tool_is_required
    File.write(File.join(@dir, "publishing.yaml"), "publishing:\n  sysext:\n    skip: []\n")
    out, status, = matrix
    refute status.success?
    assert_match(/publishing.sysext.tool must name the AuroraBoot image/, out)
  end

  # The merge job moves the plain sysext tags of every architecture.
  def test_merge_entries_name_the_architectures
    _, _, o = matrix
    assert(o.fetch("merge_matrix").all? { |j| j["archs"] == "amd64 arm64" })
  end

  def test_sysext_skip_must_name_a_layer
    File.write(File.join(@dir, "publishing.yaml"), "publishing:\n  sysext:\n    skip: [nope]\n    tool: quay.io/x/auroraboot:v1\n")
    out, status, = matrix
    refute status.success?
    assert_match(/publishing.sysext.skip names a layer that does not exist: nope/, out)
  end
end
