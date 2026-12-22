#!/usr/bin/env ruby
# frozen_string_literal: true

# Name the kernel-module layers that have no build for a kernel. Run it from
# the layers directory.
#
#   ruby scripts/canary-gaps.rb <hadron release or main> <kernel version>
#
# A layer whose kernel range (KERNEL_LAYERS in docker-bake.hcl) leaves the
# kernel out has no bake target for it, so the canary
# (.github/workflows/layers-canary.yml) does not build it and nothing in the
# run turns red. A release with this kernel would ship without that layer, and
# the canary exists to say so early. This prints a warning for each layer left
# out and writes slack_text to GITHUB_OUTPUT, the message the canary posts to
# Slack. Nothing is written when every layer has a build for the kernel.
#
# Environment:
#   GITHUB_OUTPUT                          where slack_text is written, when set
#   BAKE_PRINT_FILE, BAKE_VARIABLES_FILE   as in layer-matrix.rb

require "json"
require_relative "layer-matrix"

# The kernel-module layers that have no bake target for the kernel, as
# layer => kernel range.
def left_out(hadron, kernel)
  bake = JSON.parse(bake_print([{ "hadron" => hadron, "kernel" => kernel }]))
  kernel_layers = JSON.parse(bake_variables.fetch("KERNEL_LAYERS"))
  targets = bake.fetch("target").select { |_, t| t.dig("labels", KERNEL_LABEL) == kernel }
  kernel_layers.reject { |layer, _| targets.any? { |_, t| t["context"] == layer } }
end

def gaps_main(args)
  abort "usage: canary-gaps.rb <hadron release or main> <kernel version>" unless args.length == 2

  hadron, kernel = args
  kernel = normalize_kernel(kernel)
  abort "#{kernel.inspect} is not a kernel version" unless kernel.match?(KERNEL_FORMAT)

  gaps = left_out(hadron, kernel)
  if gaps.empty?
    puts "Every kernel-module layer has a build for kernel #{kernel}."
    return
  end

  gaps.each do |layer, range|
    puts "::warning title=#{layer} has no build for kernel #{kernel}::#{layer} is not built for kernel #{kernel}: " \
         "it is outside the kernel range \"#{range}\" that KERNEL_LAYERS in docker-bake.hcl gives #{layer}."
  end
  text = "Kernel #{kernel} of the Hadron #{hadron} build is outside the kernel range of #{gaps.keys.join(", ")}, " \
         "so no layer is built for it. A release with this kernel would ship without #{gaps.keys.join(", ")}: " \
         "move the layer to a version that supports it, or hold the kernel back."
  File.open(ENV["GITHUB_OUTPUT"], "a") { |f| f.puts("slack_text=#{text}") } if ENV["GITHUB_OUTPUT"]
end

gaps_main(ARGV) if $PROGRAM_NAME == __FILE__
