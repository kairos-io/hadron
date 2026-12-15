# frozen_string_literal: true

# Checks that keep the layers directory and its workflows honest: the parts
# nothing would turn red on its own. Ported from the workflow policy test of
# kairos-io/hadron-layers (.github/workflows/build_test.sh), for the checks that
# still apply here, and extended with the ones that keep the layers out of the
# Hadron build.
#
#   ruby layers/tests/layers_policy_test.rb
#
# It reads YAML and HCL text only: no docker, no network.

require "minitest/autorun"
require "yaml"

class LayersPolicyTest < Minitest::Test
  REPO = File.expand_path("../..", __dir__)
  LAYERS = File.join(REPO, "layers")
  BAKE = File.read(File.join(LAYERS, "docker-bake.hcl"))
  WORKFLOWS = File.join(REPO, ".github", "workflows")

  def workflow(name)
    YAML.safe_load_file(File.join(WORKFLOWS, name), aliases: true)
  end

  # YAML reads the `on:` key as true.
  def triggers(name)
    w = workflow(name)
    w["on"] || w[true]
  end

  def layer_dirs
    Dir.glob(File.join(LAYERS, "*/Dockerfile")).map { |f| File.basename(File.dirname(f)) }.sort
  end

  # name => body of every `target "name" { ... }` block, up to the first line
  # that is a lone closing brace.
  def targets
    BAKE.scan(/^target "([^"]+)" \{\n(.*?)^\}/m).to_h
  end

  def kernel_layers
    block = BAKE[/^variable "KERNEL_LAYERS" \{\n(.*?)^\}/m, 1] or flunk "no KERNEL_LAYERS variable in docker-bake.hcl"
    names = block.scan(/^\s+([a-z0-9-]+)\s*=/).flatten - ["default"]
    refute_empty names, "read no layer out of KERNEL_LAYERS. The file was reshaped; teach this test the new shape."
    names
  end

  # ---- The layers stay out of the Hadron build.

  def test_dockerignore_drops_the_layers_directory
    lines = File.readlines(File.join(REPO, ".dockerignore"), chomp: true)
    assert_includes lines, "layers/", ".dockerignore must drop layers/ so a layer change never reaches the Hadron build context"
    refute(lines.any? { |l| l.start_with?("!layers") }, ".dockerignore must not let any part of layers/ back in")
  end

  def test_hadron_dockerfile_reads_nothing_from_layers
    refute_match(%r{^\s*(COPY|ADD)\s[^\n]*\blayers/}, File.read(File.join(REPO, "Dockerfile")))
  end

  def test_layers_workflow_runs_only_for_layer_changes
    on = triggers("layers.yml")
    want = ["layers/**", ".github/workflows/layers.yml"]
    assert_equal want, on.dig("pull_request", "paths")
    assert_equal want, on.dig("push", "paths")
  end

  # The Hadron autobumper runs updatecli.d at the root and the layers one runs
  # layers/updatecli.d. Neither may pick up the other's manifests.
  def test_autobumpers_do_not_overlap
    hadron = File.read(File.join(WORKFLOWS, "autobumper.yml"))
    refute_match(%r{layers/}, hadron)
    layers = File.read(File.join(WORKFLOWS, "layers-autobumper.yml"))
    assert_includes layers, 'Dir.glob("layers/updatecli.d/*.yaml")'
    assert_empty Dir.glob(File.join(REPO, "updatecli.d", "**", "layers*"))
  end

  # ---- Kernels come from kernels.yaml alone.

  def test_bake_file_pins_no_kernel
    assert_match(/^variable "KERNELS" \{\n  default = \[\]\n\}/, BAKE,
                 "KERNELS in docker-bake.hcl must stay empty: layers/kernels.yaml is the one list")
  end

  # KERNEL_LAYERS is the one place a layer is marked kernel-dependent. A layer
  # named there must have a target built once per kernel of its range, with
  # the exact kernel in its labels and tags; a target that does so must be
  # named there.
  def test_kernel_layers_are_built_per_kernel
    kernel_layers.each do |layer|
      body = targets.fetch(layer) { flunk "KERNEL_LAYERS names #{layer} but docker-bake.hcl has no target for it" }
      ["matrix     = { k = kernels_for(\"#{layer}\") }", "name       = kernel_target(\"#{layer}\", k)",
       "kernel_labels(k)", "tags      = kernel_tags(\"#{layer}\", k)", "KERNEL_VERSION           = k.version"].each do |want|
        assert_includes body, want, "layer '#{layer}' is in KERNEL_LAYERS but its target lacks: #{want}"
      end
    end
    BAKE.scan(/kernels_for\("([^"]+)"\)/).flatten.uniq.each do |layer|
      assert_includes kernel_layers, layer, "target '#{layer}' builds per kernel but is not in KERNEL_LAYERS"
    end
  end

  # ---- The bake file describes every layer, and describes it right.

  def test_every_layer_directory_has_a_target
    assert_equal layer_dirs, targets.keys.sort
  end

  # The toolchain image and the base image are the same Hadron release.
  def test_one_hadron_version_for_toolchain_and_base
    refute_match(/^variable "HADRON_TOOLCHAIN_VERSION"/, BAKE)
    BAKE.scan(/^\s*HADRON_TOOLCHAIN_VERSION\s*=\s*(\S+)\s*$/).flatten.each do |value|
      assert_includes %w[HADRON_VERSION k.hadron], value,
                      "HADRON_TOOLCHAIN_VERSION must come from HADRON_VERSION, or from k.hadron in a kernel-module layer"
    end
  end

  # tailscale is the one layer whose builder image is not a bake variable, so
  # its base.name label can fall behind its FROM (kairos-io/kairos#5407).
  def test_tailscale_label_matches_its_builder
    builder = File.read(File.join(LAYERS, "tailscale/Dockerfile"))[/^FROM golang:([^ @\n]+)/, 1]
    label = targets.fetch("tailscale")[/"org\.opencontainers\.image\.base\.name"\s*=\s*"[^"]*golang:([^"@]+)"/, 1]
    refute_nil builder, "no FROM golang: in tailscale/Dockerfile"
    refute_nil label, "no golang base.name label on the tailscale target"
    assert_equal builder, label, "tailscale/Dockerfile builds on golang:#{builder} but the bake label says golang:#{label}"
  end

  # `official` is a promise that something bumps the layer: it must have a
  # manifest in layers/updatecli.d, which layers-autobumper.yml runs.
  def test_official_layers_have_a_manifest
    targets.each do |name, body|
      support = body[/common_labels\("[^"]*",\s*"[^"]*",\s*"([^"]*)"\)/, 1] ||
                body[/"io\.kairos\.hadron\.layer\.support"\s*=\s*"([^"]*)"/, 1]
      assert_includes %w[official community], support, "layer '#{name}' must declare support official or community"
      next unless support == "official"

      assert File.file?(File.join(LAYERS, "updatecli.d", "#{name}.yaml")),
             "layer '#{name}' is official but has no layers/updatecli.d/#{name}.yaml, so nothing bumps it"
    end
  end

  def test_status_labels_are_known
    BAKE.scan(/"io\.kairos\.hadron\.layer\.status"\s*=\s*"([^"]*)"/).flatten.each do |status|
      assert_includes %w[stable beta alpha], status
    end
  end
end
