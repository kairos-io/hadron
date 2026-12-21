#!/usr/bin/env ruby
# frozen_string_literal: true

# Read and update kernels.yaml, the list of kernels the kernel-module layers
# are built for. Run it from the layers directory.
#
#   ruby scripts/kernels.rb override
#       Write docker-bake.override.json, which docker buildx bake reads on top
#       of docker-bake.hcl, with KERNELS set from kernels.yaml.
#
#   ruby scripts/kernels.rb add <hadron release> <kernel version>
#       Put the kernel of a new Hadron release at the top of kernels.yaml.
#       Nothing changes when that kernel is already the newest entry: the
#       release kept the kernel of the release before it, so there is nothing
#       to rebuild. A kernel further down the list (a release that went back
#       to an older kernel) moves to the top under the new release, so each
#       kernel is listed once, with the newest release that shipped it. The
#       list keeps the newest MAX_KERNELS entries, not counting the pinned
#       ones (see below), which are never dropped. A release older than the
#       newest one listed is refused: the list is newest first, and a backport
#       release does not decide what the newest kernel is.
#       Prints whether the file changed, and writes changed=true or
#       changed=false to GITHUB_OUTPUT when that is set.
#
#   ruby scripts/kernels.rb canary <kernel version>
#       Write docker-bake.override.json for a build against the Hadron main
#       build, which has no release yet: one kernel, the one main ships, whose
#       toolchain and base image are the `main` tags. Prints whether that
#       kernel is one the layers are built for already, and writes
#       needed=true or needed=false to GITHUB_OUTPUT when that is set. A
#       kernel in kernels.yaml was built from a release, so the canary has
#       nothing to tell about it.
#
# An entry may carry `pinned: true`. It stays in the list however old it gets
# and does not count against MAX_KERNELS. It is for the Hadron release a
# published Kairos image is built on: a node on that image never moves to the
# newest Hadron, so it needs a layer built for its own kernel.
#
# kernels.yaml is YAML, so this is ruby: no shell in this repository reads
# JSON or YAML.

require "json"
require "yaml"

KERNELS_FILE = "kernels.yaml"
OVERRIDE_FILE = "docker-bake.override.json"
MAX_KERNELS = 4
HADRON_FORMAT = /\Av\d+\.\d+\.\d+\z/
KERNEL_FORMAT = /\A\d+\.\d+\.\d+\z/

HEADER = <<~YAML
  # The kernels the kernel-module layers (KERNEL_LAYERS in docker-bake.hcl) are
  # built for, newest first, at most 4: the kernel of the newest Hadron release
  # and the distinct kernels Hadron shipped before it. Each entry names the
  # Hadron release whose toolchain image builds that kernel. A release that kept
  # the kernel of the release before it adds nothing here.
  #
  # An entry with `pinned: true` is the Hadron release a published Kairos image
  # is built on (the base_image of .github/workflows/master.yaml in
  # kairos-io/kairos). It is kept however old it gets and is not one of the 4.
  # Move the pin by hand when Kairos moves to another Hadron release.
  #
  # .github/workflows/layers-release.yml updates this file when a release
  # changes the kernel (scripts/kernels.rb add), so edit it by hand only to fix
  # it. scripts/kernels.rb rewrites the whole file, this comment included.
YAML

# A kernel.org version with two parts (7.3) is written with three (7.3.0), the
# form the running kernel reports and the form the tags use.
def normalize_kernel(version)
  version.to_s.count(".") == 1 ? "#{version}.0" : version.to_s
end

def load_kernels(file = KERNELS_FILE)
  list = YAML.safe_load_file(file)
  abort "#{file} must be a list of {hadron, kernel} entries" unless list.is_a?(Array)
  unpinned = list.count { |e| !(e.is_a?(Hash) && e["pinned"]) }
  abort "#{file} lists #{unpinned} unpinned kernels, at most #{MAX_KERNELS} are kept" if unpinned > MAX_KERNELS

  list.each do |entry|
    unless entry.is_a?(Hash) && [%w[hadron kernel], %w[hadron kernel pinned]].include?(entry.keys.sort)
      abort "#{file}: every entry has exactly the keys hadron and kernel (and pinned when it is pinned), got #{entry.inspect}"
    end
    abort "#{file}: pinned must be true, got #{entry["pinned"].inspect}" if entry.key?("pinned") && entry["pinned"] != true
    abort "#{file}: #{entry["hadron"].inspect} is not a release tag vX.Y.Z" unless entry["hadron"].to_s.match?(HADRON_FORMAT)
    abort "#{file}: #{entry["kernel"].inspect} is not a kernel version X.Y.Z" unless entry["kernel"].to_s.match?(KERNEL_FORMAT)
  end
  kernels = list.map { |e| e["kernel"] }
  abort "#{file} lists a kernel twice: #{kernels.join(", ")}" unless kernels.uniq == kernels
  hadrons = list.map { |e| Gem::Version.new(e["hadron"].delete_prefix("v")) }
  abort "#{file} must list the newest Hadron release first" unless hadrons == hadrons.sort.reverse

  list
end

def write_kernels(list, file = KERNELS_FILE)
  body = list.map do |e|
    "- hadron: #{e["hadron"]}\n  kernel: #{e["kernel"]}\n#{"  pinned: true\n" if e["pinned"]}"
  end.join
  File.write(file, HEADER + body)
end

def write_override(list = load_kernels)
  kernels = list.map { |e| { "version" => e["kernel"], "hadron" => e["hadron"] } }
  File.write(OVERRIDE_FILE, "#{JSON.pretty_generate("variable" => { "KERNELS" => { "default" => kernels } })}\n")
end

# Returns [changed, message].
def add_kernel(list, hadron, kernel)
  kernel = normalize_kernel(kernel)
  abort "#{hadron.inspect} is not a release tag vX.Y.Z" unless hadron.match?(HADRON_FORMAT)
  abort "#{kernel.inspect} is not a kernel version" unless kernel.match?(KERNEL_FORMAT)

  newest = list.first
  if newest && newest["kernel"] == kernel
    return [false, "Hadron #{hadron} ships kernel #{kernel}, the kernel of #{newest["hadron"]}: nothing to rebuild"]
  end
  if newest && Gem::Version.new(hadron.delete_prefix("v")) <= Gem::Version.new(newest["hadron"].delete_prefix("v"))
    return [false, "Hadron #{hadron} is not newer than #{newest["hadron"]}, the newest release listed: left alone"]
  end

  # A pinned entry of the same kernel keeps its pin under the new release.
  fresh = { "hadron" => hadron, "kernel" => kernel }
  fresh["pinned"] = true if list.any? { |e| e["kernel"] == kernel && e["pinned"] }
  list.replace([fresh] + list.reject { |e| e["kernel"] == kernel })
  # Drop the oldest unpinned entries until MAX_KERNELS of them are left.
  while list.count { |e| !e["pinned"] } > MAX_KERNELS
    list.delete_at(list.rindex { |e| !e["pinned"] })
  end
  [true, "Hadron #{hadron} ships kernel #{kernel}: added, kernel-module layers build for " \
         "#{list.map { |e| e["kernel"] }.join(", ")}"]
end

# The kernel of the Hadron main build against the kernels of the releases.
# Returns [needed, message].
def canary_needed(list, kernel)
  kernel = normalize_kernel(kernel)
  abort "#{kernel.inspect} is not a kernel version" unless kernel.match?(KERNEL_FORMAT)

  known = list.find { |e| e["kernel"] == kernel }
  if known
    [false, "Hadron main ships kernel #{kernel}, the kernel of #{known["hadron"]}: the layers are built for it already"]
  else
    [true, "Hadron main ships kernel #{kernel}, which no release has: building the kernel-module layers against it"]
  end
end

def main(args)
  case args
  in ["override"]
    write_override
    puts "wrote #{OVERRIDE_FILE}"
  in ["add", hadron, kernel]
    list = load_kernels
    changed, message = add_kernel(list, hadron, kernel)
    write_kernels(list) if changed
    puts message
    File.open(ENV["GITHUB_OUTPUT"], "a") { |f| f.puts("changed=#{changed}") } if ENV["GITHUB_OUTPUT"]
  in ["canary", kernel]
    needed, message = canary_needed(load_kernels, kernel)
    write_override([{ "hadron" => "main", "kernel" => normalize_kernel(kernel) }])
    puts message
    File.open(ENV["GITHUB_OUTPUT"], "a") { |f| f.puts("needed=#{needed}") } if ENV["GITHUB_OUTPUT"]
  else
    abort "usage: kernels.rb override | kernels.rb add <hadron release> <kernel version> | kernels.rb canary <kernel version>"
  end
end

main(ARGV) if $PROGRAM_NAME == __FILE__
