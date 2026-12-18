#!/usr/bin/env ruby
# frozen_string_literal: true

# Check that the kernel-module layers are published for the kernel of a Hadron
# release. Run it from the layers directory.
#
#   ruby scripts/release-coverage.rb <hadron release> <kernel version>
#
# A Hadron release is tagged on a schedule, and nobody has to do anything for
# it. Its kernel reaches the kernel-module layers through a pull request on
# kernels.yaml that somebody has to merge (.github/workflows/layers-release.yml).
# Until that pull request is merged and built, an image of the new release has
# no drbd or zfs module to load, and nothing says so. This does: it fails when
# a kernel-module layer has no published build for the kernel and the release
# is older than GRACE_HOURS. Inside that time it only reports.
#
# When it fails for that reason it also writes slack_text to GITHUB_OUTPUT: the
# message layers-release.yml posts to Slack, so that somebody takes over.
#
# A layer whose kernel range (KERNEL_LAYERS in docker-bake.hcl) leaves the
# kernel out is a warning and does not fail the check: nothing can build it
# until its upstream supports that kernel.
#
# Environment:
#   RELEASED_AT   when the release was published, ISO 8601. Read from the
#                 GitHub release with gh when unset.
#   GRACE_HOURS   how long a release may go without its layers (default 24)
#   GITHUB_OUTPUT where slack_text is written, when set
#   NOW           the current time, ISO 8601 (for the tests)
#   BAKE_PRINT_FILE, BAKE_VARIABLES_FILE   as in layer-matrix.rb
#
# The published images are read with `docker buildx imagetools inspect`, which
# needs no login for a public package.

require "json"
require "time"
require_relative "layer-matrix"

# The kernel builds this release needs and does not have, as layer => image
# reference, and the layers that do not build for its kernel at all.
def coverage(hadron, kernel)
  bake = JSON.parse(bake_print([{ "hadron" => hadron, "kernel" => kernel }]))
  kernel_layers = JSON.parse(bake_variables.fetch("KERNEL_LAYERS"))
  targets = bake.fetch("target").select { |_, t| t.dig("labels", KERNEL_LABEL) == kernel }

  missing = {}
  unsupported = []
  kernel_layers.each do |layer, range|
    _, target = targets.find { |_, t| t["context"] == layer }
    if target.nil?
      unsupported << [layer, range]
      next
    end

    image = target.fetch("tags").first.sub(%r{:[^:/]*\z}, "")
    ref = "#{image}:#{software_version(layer)}-k#{kernel}"
    platforms = target.fetch("platforms", ARCHES.map { |a| "linux/#{a}" })
    if published?(ref, platforms)
      puts "#{ref} is published"
    else
      missing[layer] = ref
    end
  end
  [missing, unsupported]
end

def released_at(hadron)
  return Time.iso8601(ENV["RELEASED_AT"]) if ENV["RELEASED_AT"]

  Time.iso8601(JSON.parse(run("gh", "release", "view", hadron, "--json", "publishedAt")).fetch("publishedAt"))
end

def coverage_main(args)
  abort "usage: release-coverage.rb <hadron release> <kernel version>" unless args.length == 2

  hadron, kernel = args
  abort "#{hadron.inspect} is not a release tag vX.Y.Z" unless hadron.match?(HADRON_FORMAT)
  kernel = normalize_kernel(kernel)
  abort "#{kernel.inspect} is not a kernel version" unless kernel.match?(KERNEL_FORMAT)

  missing, unsupported = coverage(hadron, kernel)
  unsupported.each do |layer, range|
    puts "::warning title=#{layer} has no build for Hadron #{hadron}::#{layer} #{software_version(layer)} is not built " \
         "for kernel #{kernel}: it is outside the kernel range \"#{range}\" that KERNEL_LAYERS in docker-bake.hcl gives #{layer}."
  end
  if missing.empty?
    puts "Hadron #{hadron} (kernel #{kernel}) has every kernel-module layer that builds for its kernel."
    return
  end

  now = ENV["NOW"] ? Time.iso8601(ENV["NOW"]) : Time.now
  age = ((now - released_at(hadron)) / 3600).floor
  grace = Integer(ENV.fetch("GRACE_HOURS", "24"))
  detail = "Hadron #{hadron} ships kernel #{kernel} and these are not published: #{missing.values.join(", ")}. " \
           "The release is #{age} hours old. Merge the pull request that adds kernel #{kernel} to " \
           "layers/kernels.yaml (branch layers-kernel-#{kernel}), or fix its layers.yml run if that is red."
  if age < grace
    puts "::notice title=The layers for Hadron #{hadron} are not published yet::#{detail} This check fails after #{grace} hours."
    return
  end

  puts "::error title=Hadron #{hadron} has no kernel-module layers::#{detail}"
  if ENV["GITHUB_OUTPUT"]
    text = "Hadron `#{hadron}` came out #{age} hours ago and these layers are still not published for its " \
           "kernel #{kernel}: #{missing.keys.join(", ")}. The pull request that adds the kernel needs an approval " \
           "and a merge. If it is merged, its layers build on main needs a look."
    File.open(ENV["GITHUB_OUTPUT"], "a") { |f| f.puts("slack_text=#{text}") }
  end
  exit 1
end

coverage_main(ARGV) if $PROGRAM_NAME == __FILE__
