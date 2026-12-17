#!/usr/bin/env ruby
# frozen_string_literal: true

# Work out what .github/workflows/layers.yml builds and publishes. Run it from
# the layers directory.
#
# A layer is a directory with a Dockerfile. Every layer is built once per
# architecture. A kernel-module layer, one named in KERNEL_LAYERS of
# docker-bake.hcl, is built once per architecture and per kernel it builds
# for, and each build is published as <version>-k<kernel>. The build for the
# kernel of the newest Hadron release, the first entry of kernels.yaml the
# layer builds for, is also published as the plain <version>, so a reference
# without the suffix keeps working.
#
# A build whose tag is already published from the same recipe is skipped. The
# recipe is a hash of the layer directory and of its resolved bake target, and
# the build publishes it as the label io.kairos.hadron.layer.recipe. So a layer
# whose image is not published is built, and a change to the layer (a new
# upstream version, a bumped dependency, a fixed recipe) rebuilds it, for
# every kernel when it is a kernel-module layer. A new kernel in KERNELS (a new
# Hadron release) is built for every kernel-module layer, which matters most:
# a kernel build is expensive, with up to four kernels per layer each
# preparing its own kernel tree. A kernel outside a layer's range is reported
# as a warning and not built. An image published before the label existed has
# none, so it is built once more and carries the label from then on.
#
# The modules of a kernel build are signed (MODULE_SIGNING_CERT_FPR in
# docker-bake.hcl). The key is not part of the recipe, and a build published
# under another key is not built again: see recipe.
#
# The kernel list is kernels.yaml and nothing else. Before it asks bake for the
# targets, this writes docker-bake.override.json from it (scripts/kernels.rb),
# so the per-kernel targets bake prints are the kernels of that file.
#
# Anything here that reads JSON or YAML is ruby on purpose: the shell around it
# in the workflow handles neither.
#
# Environment:
#   KERNELS_FILE         kernel list (default kernels.yaml)
#   RUNNERS              runner settings file (default runners.yaml)
#   PUBLISHING           publishing settings file (default publishing.yaml)
#   REBUILD              "true" builds every layer even when published
#   MODULE_SIGNING_CERT_FPR  read by bake, not by this script: the sha256 of
#                        the certificate the kernel builds must be signed with
#   BAKE_PRINT_FILE      read `docker buildx bake --print` from this file, and
#                        write no override
#   BAKE_VARIABLES_FILE  read `docker buildx bake --list type=variables,format=json`
#                        from this file
#   GITHUB_OUTPUT        where build_matrix, merge_matrix and
#                        sysext_skip_layers and auroraboot_image are written (standard output when
#                        unset)
#
# The published images are read with `docker buildx imagetools inspect`, which
# needs no login for a public package.

require "digest"
require "json"
require "open3"
require "yaml"
require_relative "kernels"

RECIPE_LABEL = "io.kairos.hadron.layer.recipe"
KERNEL_LABEL = "io.kairos.hadron.layer.kernel-version"
# The certificate the modules of a kernel build are signed with, and the build
# argument that carries it. docker-bake.hcl sets both from
# MODULE_SIGNING_CERT_FPR, and the label is "none" for unsigned modules.
SIGNER_LABEL = "io.kairos.hadron.layer.module-signer"
SIGNER_ARG = "MODULE_SIGNING_CERT_FPR"
ARCHES = %w[amd64 arm64].freeze

def run(*cmd)
  out, err, status = Open3.capture3(*cmd)
  abort "#{cmd.join(" ")} failed: #{err}" unless status.success?
  out
end

def bake_print(kernels)
  return File.read(ENV["BAKE_PRINT_FILE"]) if ENV["BAKE_PRINT_FILE"]

  write_override(kernels)
  run("docker", "buildx", "bake", "--progress=quiet", "--print")
end

def bake_variables
  json = if ENV["BAKE_VARIABLES_FILE"]
           File.read(ENV["BAKE_VARIABLES_FILE"])
         else
           run("docker", "buildx", "bake", "--progress=quiet", "--list", "type=variables,format=json")
         end
  JSON.parse(json).to_h { |v| [v["name"], v["value"]] }
end

# Every directory with a Dockerfile is a layer, named after the directory.
def discover_layers
  Dir.glob("*/Dockerfile").map { |f| File.dirname(f) }.sort
end

# Convention shared with the README: the first ARG with a default value whose
# name ends in _VERSION, other than the Hadron toolchain and base versions, is
# the software version the image is tagged with.
def software_version(layer)
  line = File.foreach(File.join(layer, "Dockerfile")).find do |l|
    l.match?(/\AARG [A-Z][A-Z_0-9]*_VERSION=/) && !l.match?(/\AARG (HADRON_TOOLCHAIN_VERSION|HADRON_VERSION)=/)
  end
  abort "no software _VERSION ARG with a default value in #{layer}/Dockerfile" unless line

  line.split("=", 2).last.strip
end

def deep_sort(value)
  case value
  when Hash then value.keys.sort.to_h { |k| [k, deep_sort(value[k])] }
  when Array then value.map { |v| deep_sort(v) }
  else value
  end
end

# Hash of every file in the layer directory and of the resolved bake target
# without its tags (the tags say where the image goes, not what is in it) and
# without the module signing key. The key is not the same on a pull request,
# which signs with the public CI key, and on main, so with the key in it a
# pull request would never find a published build and would build every
# kernel again.
#
# The key of a published build is not compared with the key of this run
# either. A kernel trusts the key its own release was signed with, so after a
# change of the release key the builds for the older kernels are right as
# they are, and a build under the new key would be one those kernels refuse.
def recipe(layer, target_definition, sysext_tool = "")
  digest = Digest::SHA256.new
  Dir.glob("#{layer}/**/*", File::FNM_DOTMATCH).select { |f| File.file?(f) }.sort.each do |file|
    digest << file << "\0" << File.binread(file) << "\0"
  end
  # The sysext is made from the image by this tool, so a new version of it
  # is a new recipe for every layer that gets a sysext.
  digest << "sysext-tool=#{sysext_tool}\0"
  definition = target_definition.reject { |k, _| k == "tags" }
  definition["args"] = definition["args"].reject { |k, _| k == SIGNER_ARG } if definition["args"]
  definition["labels"] = definition["labels"].reject { |k, _| k == SIGNER_LABEL } if definition["labels"]
  digest << JSON.generate(deep_sort(definition))
  digest.hexdigest[0, 16]
end

# True when image:tag is published for every platform and every one carries
# the expected recipe label. Without one, when it is published for every
# platform, whatever it was built from (scripts/release-coverage.rb).
def published?(ref, platforms, expected = nil)
  out, _err, status = Open3.capture3("docker", "buildx", "imagetools", "inspect", ref, "--format", "{{json .Image}}")
  return false unless status.success?

  images = JSON.parse(out)
  images = { platforms.first => images } if images.is_a?(Hash) && images.key?("config")
  return false unless images.is_a?(Hash)

  platforms.all? do |platform|
    config = images.dig(platform, "config")
    next false unless config

    expected.nil? || config.dig("Labels", RECIPE_LABEL) == expected
  end
rescue JSON::ParserError
  false
end

def publishing_config
  YAML.safe_load_file(ENV.fetch("PUBLISHING", "publishing.yaml"))
end

# The AuroraBoot image layers.yml makes the sysexts with.
def sysext_tool
  tool = publishing_config.dig("publishing", "sysext", "tool")
  abort "publishing.sysext.tool must name the AuroraBoot image that makes the sysexts" unless tool.is_a?(String) && !tool.empty?

  tool
end

def sysext_skip_layers(layers)
  config = publishing_config
  skip = config.dig("publishing", "sysext", "skip") || []
  abort "publishing.sysext.skip must be a list of layer names" unless
    skip.is_a?(Array) && skip.all? { |layer| layer.is_a?(String) }
  unknown = skip - layers
  abort "publishing.sysext.skip names a layer that does not exist: #{unknown.join(", ")}" unless unknown.empty?

  skip
end

def main
  layers = discover_layers
  abort "no layer directories found; run this from the layers directory" if layers.empty?

  runners = YAML.safe_load_file(ENV.fetch("RUNNERS", "runners.yaml"))
  rebuild = ENV["REBUILD"] == "true"
  kernel_list = load_kernels(ENV.fetch("KERNELS_FILE", KERNELS_FILE))
  abort "#{ENV.fetch("KERNELS_FILE", KERNELS_FILE)} lists no kernel" if kernel_list.empty?
  kernels = kernel_list.map { |e| { "version" => e["kernel"], "hadron" => e["hadron"] } }
  bake = JSON.parse(bake_print(kernel_list))
  kernel_layers = JSON.parse(bake_variables.fetch("KERNEL_LAYERS"))
  targets = bake.fetch("target")

  heavy = runners.fetch("heavy_layers")
  unknown = heavy - layers
  abort "runners.yaml heavy_layers names a layer that does not exist: #{unknown.join(", ")}" unless unknown.empty?

  unknown = kernel_layers.keys - layers
  abort "KERNEL_LAYERS in docker-bake.hcl names a layer that does not exist: #{unknown.join(", ")}" unless unknown.empty?

  # A kernel build is any target labelled with a kernel version. Its layer is
  # the directory it builds.
  kernel_targets = targets.select { |_, t| t.dig("labels", KERNEL_LABEL) }
  kernel_targets.each do |name, t|
    next if kernel_layers.key?(t["context"])

    abort "bake target #{name} is labelled #{KERNEL_LABEL} but its layer #{t["context"]} is not in KERNEL_LAYERS of docker-bake.hcl"
  end

  runner_for = lambda do |layer, arch|
    runners.fetch(heavy.include?(layer) ? "heavy" : "light").fetch(arch)
  end

  skip_sysext = sysext_skip_layers(layers)
  tool = sysext_tool
  tool_for = ->(layer) { skip_sysext.include?(layer) ? "" : tool }

  build_jobs = []
  merge_jobs = []

  (layers - kernel_layers.keys).each do |layer|
    version = software_version(layer)
    target = targets.fetch(layer) { abort "docker-bake.hcl has no target named #{layer} for the layer #{layer}" }
    image = target.fetch("tags").first.sub(%r{:[^:/]*\z}, "")
    hash = recipe(layer, target, tool_for.call(layer))
    platforms = target.fetch("platforms", ARCHES.map { |a| "linux/#{a}" })

    unless rebuild || !published?("#{image}:#{version}", platforms, hash)
      puts "::notice title=#{layer} #{version} is up to date::#{image}:#{version} is already published from recipe #{hash}, not rebuilding it."
      next
    end

    ARCHES.each do |arch|
      build_jobs << { "id" => layer, "layer" => layer, "target" => layer, "arch" => arch,
                      "runner" => runner_for.call(layer, arch), "version" => version,
                      "kernel" => "", "tag" => version, "alias" => false, "recipe" => hash }
    end
    merge_jobs << { "id" => layer, "layer" => layer, "version" => version, "kernel" => "",
                    "tag" => version, "alias" => false, "build" => true, "arches" => ARCHES.length, "archs" => ARCHES.join(" ") }
  end

  kernel_layers.each do |layer, range|
    version = software_version(layer)
    # In the order of kernels.yaml, newest Hadron release first. The first one
    # takes the plain tag, the same build kernel_tags() in docker-bake.hcl
    # gives it to. That is not always the highest kernel version: a release
    # that goes back to an older kernel puts the older kernel first.
    order = kernels.map { |k| k["version"] }
    own = kernel_targets.select { |_, t| t["context"] == layer }
                        .sort_by { |_, t| order.index(t.dig("labels", KERNEL_LABEL)) || order.length }

    built_for = own.map { |_, t| t.dig("labels", KERNEL_LABEL) }
    kernels.each do |k|
      next if built_for.include?(k["version"])

      puts "::warning title=#{layer} skips kernel #{k["version"]}::#{layer} #{version} is not built for kernel " \
           "#{k["version"]} (Hadron #{k["hadron"]}): it is outside the kernel range \"#{range}\" that " \
           "KERNEL_LAYERS in docker-bake.hcl gives #{layer}."
    end

    own.each_with_index do |(name, t), index|
      kernel = t.dig("labels", KERNEL_LABEL)
      tag = "#{version}-k#{kernel}"
      newest = index.zero?
      image = t.fetch("tags").first.sub(%r{:[^:/]*\z}, "")
      id = "#{layer}-k#{kernel}"
      hash = recipe(layer, t, tool_for.call(layer))
      platforms = t.fetch("platforms", ARCHES.map { |a| "linux/#{a}" })

      build = rebuild || !published?("#{image}:#{tag}", platforms, hash)
      if build
        ARCHES.each do |arch|
          build_jobs << { "id" => id, "layer" => layer, "target" => name, "arch" => arch,
                          "runner" => runner_for.call(layer, arch), "version" => version,
                          "kernel" => kernel, "tag" => tag, "alias" => newest, "recipe" => hash }
        end
      else
        puts "::notice title=#{layer} #{tag} is up to date::#{image}:#{tag} is already published from recipe #{hash}, not rebuilding it."
      end
      # The plain tag follows the newest kernel even when that build is
      # already published, so it is set again on every run.
      if build || newest
        merge_jobs << { "id" => id, "layer" => layer, "version" => version, "kernel" => kernel,
                        "tag" => tag, "alias" => newest, "build" => build, "arches" => ARCHES.length, "archs" => ARCHES.join(" ") }
      end
    end
  end

  output = ["build_matrix=#{JSON.generate(build_jobs)}",
            "merge_matrix=#{JSON.generate(merge_jobs)}",
            "sysext_skip_layers=#{JSON.generate(skip_sysext)}",
            "auroraboot_image=#{tool}"]
  File.open(ENV["GITHUB_OUTPUT"], "a") { |f| f.puts(output) } if ENV["GITHUB_OUTPUT"]
  puts output
end

main if $PROGRAM_NAME == __FILE__
