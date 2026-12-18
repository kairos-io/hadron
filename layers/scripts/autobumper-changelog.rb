#!/usr/bin/env ruby
# frozen_string_literal: true

# Build the title, commit message and PR body for an Updatecli bump PR.
#
# This script is invoked by .github/workflows/autobumper.yml after
# `updatecli apply` has rewritten versions in the layer Dockerfiles,
# docker-bake.hcl and the workflows. It reads the staged diff together with the
# Updatecli manifest referenced by the UPDATECLI_MANIFEST environment variable
# and enriches the PR body with changelog context (release notes, changelog
# links and tag-to-tag compare links) for every bumped dependency.
#
# Adapted from .github/scripts/autobumper-changelog.rb, which reads only the
# root Dockerfile. Run it from the layers directory. The
# bumps it understands here are `ARG NAME=version` lines in any Dockerfile, the
# `default` of a docker-bake.hcl variable named by the manifest, `uses:
# owner/action@vN` lines in the workflows and `NAME_IMAGE: image:tag` lines.
#
# Changelog enrichment is derived automatically for sources hosted on GitHub
# and GitLab (whether declared as `githubrelease`, `gittag` or `gitlab` kinds).
# Sources that cannot be derived automatically (cgit hosts, shell/http sources,
# other forges) can supply an optional `changelog` hint block in the manifest,
# for example:
#
#   sources:
#     grep:
#       kind: gittag
#       spec:
#         url: git://git.git.savannah.gnu.org/grep.git
#       changelog:
#         url: https://git.savannah.gnu.org/cgit/grep.git/tree/NEWS
#         compare: "https://git.savannah.gnu.org/cgit/grep.git/diff/?id={new_tag}&id2={old_tag}"
#
# Supported placeholders in `changelog.url` and `changelog.compare` are
# {old}, {new} (the Dockerfile versions) and {old_tag}, {new_tag} (the upstream
# git tags reconstructed by reversing the source transformers).
#
# Outputs are written to /tmp/pr_title.txt, /tmp/commit_msg.txt and
# /tmp/pr_body.md so the calling workflow can use them with the gh CLI.

require "json"
require "net/http"
require "uri"
require "yaml"
require "cgi"

# Parse the staged diff into a list of version bumps. Removed and added lines
# are paired by their name, so the result is correct regardless of how the diff
# groups the lines. A name is
#   - the ARG name of an `ARG NAME=version` line, in any file,
#   - the action (`actions/checkout`) of a `uses: actions/checkout@v7` line,
#   - the variable of the manifest's hcl target for a `default = "v1"` line of
#     that file (hcl_vars maps file => variable),
#   - the NAME of a `NAME_IMAGE: registry/image:tag` line,
#   - NAME_IMAGE for a `tool: registry/name:tag` line (publishing.yaml).
def parse_bumps(diff_text, hcl_vars = {})
  removed = {}
  added = {}
  order = []
  file = nil
  current_var = nil

  diff_text.each_line do |line|
    if line.start_with?("+++ ")
      file = line[4..].strip.sub(%r{\Ab/}, "")
      current_var = nil
      next
    end
    next if line.start_with?("--- ")

    current_var = nil if line.start_with?("@@")
    # The `variable "NAME" {` line is context or a change just above the
    # `default` line, so a file with several bumped variables stays apart.
    if (declared = line[1..].to_s.match(/\Avariable\s+"([^"]+)"/))
      current_var = declared[1]
    end

    sign = line[0]
    next unless sign == "-" || sign == "+"

    name, version = bump_line(line[1..].strip, file, hcl_vars, current_var)
    next unless name

    if sign == "-"
      removed[name] = version
    else
      added[name] = version
      order << name unless order.include?(name)
    end
  end

  order.filter_map do |matcher|
    old_version = removed[matcher]
    new_version = added[matcher]
    next if old_version.nil? || new_version.nil? || old_version == new_version

    {
      "matcher" => matcher,
      "old_version" => old_version,
      "new_version" => new_version
    }
  end
end

# Name and version a single changed line carries, or nil.
def bump_line(text, file, hcl_vars, current_var = nil)
  if (match = text.match(/\AARG\s+([A-Z0-9_]+)=(.+)\z/))
    # A pinned checksum moves with its version. It is not a bump of its own.
    return nil if match[1].end_with?("_SHA256")

    [match[1], match[2]]
  elsif (match = text.match(/\A(?:-\s+)?uses:\s*([\w.-]+\/[\w.-]+(?:\/[\w.\/-]+)?)@(\S+)/))
    [match[1], match[2]]
  elsif (match = text.match(/\A([A-Z][A-Z0-9_]*_IMAGE):\s*\S+:([^\s:]+)\z/))
    [match[1], match[2]]
  elsif (match = text.match(%r{\Atool:\s*\S*?/([\w.-]+):([^\s:/]+)\z}))
    # The `tool: registry/name:tag` line of layers/publishing.yaml is named
    # like an `..._IMAGE` variable: NAME_IMAGE.
    ["#{match[1].upcase.tr('.-', '__')}_IMAGE", match[2]]
  elsif (match = text.match(/\Adefault\s*=\s*"([^"]+)"\z/)) && (var = hcl_variable(hcl_vars[file], current_var))
    [var, match[1]]
  end
end

# The variable a `default = "..."` line belongs to: the one just declared when
# the manifest names it, or the file's only variable when no declaration is in
# the diff.
def hcl_variable(vars, current_var)
  vars = Array(vars)
  return current_var if current_var && vars.include?(current_var)

  vars.first if current_var.nil? && vars.length == 1
end

# Short display name of a bump: GIT_VERSION -> git, LIBGPG_ERROR_VERSION ->
# libgpg-error, AURORABOOT_IMAGE -> auroraboot, actions/checkout stays.
def display_name(matcher)
  return matcher if matcher.include?("/")

  matcher.sub(/_(VERSION|IMAGE)\z/, "").downcase.tr("_", "-")
end

# owner/repository of a GitHub action reference such as
# `github/codeql-action/analyze` -> github/codeql-action.
def action_coords(matcher)
  return nil unless matcher.include?("/")

  owner, repository = matcher.split("/")
  { "owner" => owner, "repository" => repository }
end

# Apply the source transformers to a value (tag -> version). Used to match a
# GitHub release tag against the version stored in the Dockerfile.
def apply_transformers(value, transformers)
  return value if value.nil?

  Array(transformers).reduce(value.dup) do |current, transformer|
    key, spec = transformer.first

    case key
    when "trimprefix"
      current.start_with?(spec.to_s) ? current.delete_prefix(spec.to_s) : current
    when "trimsuffix"
      current.end_with?(spec.to_s) ? current.delete_suffix(spec.to_s) : current
    when "replacer"
      current.gsub(spec.fetch("from").to_s, spec.fetch("to").to_s)
    else
      current
    end
  end
end

# Reverse the source transformers (version -> tag) so we can reconstruct the
# upstream git tag from the value stored in the Dockerfile. This is a
# best-effort inverse of apply_transformers used to build compare links.
def reverse_transformers(value, transformers)
  return value if value.nil?

  Array(transformers).reverse.reduce(value.dup) do |current, transformer|
    key, spec = transformer.first

    case key
    when "trimprefix"
      current.start_with?(spec.to_s) ? current : spec.to_s + current
    when "trimsuffix"
      current.end_with?(spec.to_s) ? current : current + spec.to_s
    when "replacer"
      current.gsub(spec.fetch("to").to_s, spec.fetch("from").to_s)
    else
      current
    end
  end
end

# Substitute {old}, {new}, {old_tag} and {new_tag} placeholders in a template.
def render_template(template, bump)
  template.to_s
          .gsub("{old}", bump["old_version"].to_s)
          .gsub("{new}", bump["new_version"].to_s)
          .gsub("{old_tag}", bump["old_tag"].to_s)
          .gsub("{new_tag}", bump["new_tag"].to_s)
end

def github_api_get(url, token)
  uri = URI(url)
  request = Net::HTTP::Get.new(uri)
  request["Accept"] = "application/vnd.github+json"
  request["User-Agent"] = "hadron-layers-autobumper"
  request["Authorization"] = "Bearer " + token unless token.to_s.empty?

  Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https") do |http|
    response = http.request(request)
    raise "GitHub API request failed for #{url}: #{response.code} #{response.message}" unless response.is_a?(Net::HTTPSuccess)

    JSON.parse(response.body)
  end
end

def http_get_json(url)
  uri = URI(url)
  request = Net::HTTP::Get.new(uri)
  request["Accept"] = "application/json"
  request["User-Agent"] = "hadron-layers-autobumper"

  Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https") do |http|
    response = http.request(request)
    raise "Request failed for #{url}: #{response.code} #{response.message}" unless response.is_a?(Net::HTTPSuccess)

    JSON.parse(response.body)
  end
end

# Extract the GitHub owner/repository from a git remote URL, if any.
def github_coords(url)
  match = url.to_s.match(%r{github\.com[/:]+([^/]+)/([^/]+?)(?:\.git)?/?$})
  return nil unless match

  { "owner" => match[1], "repository" => match[2] }
end

# Extract the GitLab host and project path from a git remote URL, if any.
def gitlab_coords(url)
  match = url.to_s.match(%r{(?:https?://|git://)?(gitlab[^/]*)/(.+?)(?:\.git)?/?$})
  return nil unless match

  { "host" => match[1], "path" => match[2] }
end

# Look up the GitHub release matching the bumped version and return its URL and
# notes. Falls back to the releases index link when the release cannot be found
# or the API is unreachable.
def fetch_github_release(bump, token)
  owner = bump["owner"]
  repository = bump["repository"]
  return {} if owner.to_s.empty? || repository.to_s.empty?

  begin
    1.upto(10) do |page|
      releases = github_api_get("https://api.github.com/repos/#{owner}/#{repository}/releases?per_page=100&page=#{page}", token)
      break if releases.empty?

      matched = releases.find do |release|
        apply_transformers(release["tag_name"].to_s, bump["transformers"]) == bump["new_version"]
      end

      return {
        "release_url" => matched["html_url"],
        "release_notes" => matched["body"].to_s,
        "release_notes_status" => matched["body"].to_s.strip.empty? ? "empty" : "available"
      } if matched
    end
  rescue StandardError => e
    warn "Unable to fetch release details for #{owner}/#{repository}: #{e.message}"
    return {
      "release_url" => "https://github.com/#{owner}/#{repository}/releases",
      "release_notes_status" => "lookup_failed"
    }
  end

  {
    "release_url" => "https://github.com/#{owner}/#{repository}/releases",
    "release_notes_status" => "unavailable"
  }
end

# Best-effort lookup of a GitLab release's notes for the bumped tag. GitLab
# public projects allow unauthenticated reads, so no token is required.
def fetch_gitlab_release(bump)
  host = bump["gitlab_host"]
  path = bump["gitlab_path"]
  return {} if host.to_s.empty? || path.to_s.empty?

  encoded = CGI.escape(path)
  tag = bump["new_tag"]

  begin
    release = http_get_json("https://#{host}/api/v4/projects/#{encoded}/releases/#{CGI.escape(tag)}")
    notes = release["description"].to_s
    {
      "release_notes" => notes,
      "release_notes_status" => notes.strip.empty? ? "empty" : "available"
    }
  rescue StandardError => e
    warn "Unable to fetch GitLab release for #{path} #{tag}: #{e.message}"
    {}
  end
end

FENCE = /\A {0,3}(`{3,}|~{3,})/

# Wrap @mentions and bare issue references (#123, GH-123) in backticks so the
# excerpt neither notifies upstream users nor links to this repository's own
# issues. Text already inside inline code spans is left alone.
def defang_line(line)
  line.split(/(`[^`\n]*`)/, -1).each_with_index.map do |part, index|
    next part if index.odd?

    part.gsub(%r{(?<![\w`/])@[A-Za-z0-9][A-Za-z0-9-]*(?:/[A-Za-z0-9][\w.-]*)?}) { "`#{Regexp.last_match(0)}`" }
        .gsub(/(?<![\w&`\/])(?:#|GH-)\d+\b/i) { "`#{Regexp.last_match(0)}`" }
  end.join
end

# Defang every line outside fenced code blocks and close a fence the excerpt
# leaves open, so the closing </details> is not swallowed into a code block.
def sanitize_notes(text)
  open_fence = nil
  lines = text.lines.map do |line|
    marker = line[FENCE, 1]
    if open_fence.nil?
      if marker
        open_fence = marker
        line
      else
        defang_line(line)
      end
    else
      if marker && marker[0] == open_fence[0] && marker.length >= open_fence.length && line.strip == marker
        open_fence = nil
      end
      line
    end
  end

  result = lines.join
  result << "\n#{open_fence}" if open_fence
  result
end

def format_notes(notes, limit: 1200, max_lines: 25)
  text = notes.to_s.gsub("\r\n", "\n").strip
  return nil if text.empty?

  excerpt = text.lines.first(max_lines).join.strip
  truncated = text.lines.length > max_lines

  if excerpt.length > limit
    excerpt = excerpt[0, limit].rstrip + "…"
    truncated = true
  end

  [sanitize_notes(excerpt), truncated]
end

# Render the release notes excerpt block (folded <details>) or a short status
# line explaining why no excerpt is available.
def render_notes(bump)
  notes = format_notes(bump["release_notes"])
  if notes
    excerpt, truncated = notes
    block = +"- Notes:\n\n"
    block << "<details>\n"
    block << "<summary>Release notes excerpt#{truncated ? " (truncated)" : ""}</summary>\n\n"
    block << excerpt
    block << "\n\n</details>\n\n"
    block
  else
    case bump["release_notes_status"]
    when "empty"
      "- Notes: no release notes published for this release\n"
    when "lookup_failed"
      "- Notes: unable to retrieve release notes during the workflow run\n"
    when "available"
      "- Notes: unavailable for this release\n"
    else
      nil
    end
  end
end

# Build the markdown changelog lines for a single bump.
def changelog_lines(bump, token)
  lines = []

  if bump["github_owner"] && bump["github_repository"]
    owner = bump["github_owner"]
    repository = bump["github_repository"]
    bump.merge!(fetch_github_release(bump.merge("owner" => owner, "repository" => repository), token))

    status = bump["release_notes_status"]
    if %w[available empty].include?(status) && !bump["release_url"].to_s.empty?
      lines << "- Release: [#{owner}/#{repository} #{bump["new_version"]}](#{bump["release_url"]})\n"
    else
      lines << "- Release: [#{owner}/#{repository} releases](https://github.com/#{owner}/#{repository}/releases)\n"
    end

    notes = render_notes(bump)
    lines << notes if notes

    compare = "https://github.com/#{owner}/#{repository}/compare/#{bump["old_tag"]}...#{bump["new_tag"]}"
    lines << "- Compare: [#{bump["old_tag"]}...#{bump["new_tag"]}](#{compare})\n"
    return lines
  end

  if bump["gitlab_host"] && bump["gitlab_path"]
    host = bump["gitlab_host"]
    path = bump["gitlab_path"]
    bump.merge!(fetch_gitlab_release(bump))

    notes = render_notes(bump)
    lines << notes if notes

    compare = "https://#{host}/#{path}/-/compare/#{bump["old_tag"]}...#{bump["new_tag"]}"
    lines << "- Compare: [#{bump["old_tag"]}...#{bump["new_tag"]}](#{compare})\n"
    return lines
  end

  hint = bump["changelog_hint"]
  if hint.is_a?(Hash)
    if hint["url"]
      lines << "- Changelog: [#{bump.fetch("name")}](#{render_template(hint["url"], bump)})\n"
    end
    if hint["compare"]
      lines << "- Compare: [#{bump["old_tag"]}...#{bump["new_tag"]}](#{render_template(hint["compare"], bump)})\n"
    end
    return lines unless lines.empty?
  end

  if bump["source_url"].to_s.empty?
    lines << "- Source: #{bump["source_kind"] || "unknown"}\n"
  else
    lines << "- Source: [upstream](#{bump["source_url"]}) (#{bump["source_kind"]})\n"
  end
  lines << "- Notes: unavailable for this source type\n"
  lines
end

# The name a target bumps: the ARG of a dockerfile target, the variable of an
# hcl target on `variable.NAME.default`, or the ARG a file target rewrites with
# a `^ARG NAME=` matchpattern (used where a dockerfile target would also hit a
# bare `ARG NAME` re-declared inside a stage).
def target_matcher(target)
  spec = target["spec"] || {}
  matcher = spec.dig("instruction", "matcher")
  return matcher unless matcher.to_s.empty?

  if target["kind"] == "hcl" && spec["path"].to_s.match?(/\Avariable\.[^.]+\.default\z/)
    spec["path"].split(".")[1]
  elsif target["kind"] == "file" && (match = spec["matchpattern"].to_s.match(/\^ARG\s+([A-Z0-9_]+)=/))
    match[1]
  end
end

return unless __FILE__ == $PROGRAM_NAME

manifest = YAML.safe_load(File.read(ENV.fetch("UPDATECLI_MANIFEST")), aliases: false)
targets = manifest.fetch("targets", {})
sources = manifest.fetch("sources", {})

target_lookup = {}
hcl_vars = {}
targets.each do |target_name, target|
  matcher = target_matcher(target)
  next if matcher.to_s.empty?

  (hcl_vars[target.dig("spec", "file")] ||= []) << matcher if target["kind"] == "hcl"

  target_lookup[matcher] = {
    "target_name" => target_name,
    "sourceid" => target["sourceid"]
  }
end

# A bump without a matching target (a `uses:` line found by the actions
# crawler, an `..._IMAGE:` line of a file target) belongs to the manifest's only
# source when it has exactly one.
only_sourceid = sources.length == 1 ? sources.keys.first : nil

# --relative: run from the layers directory, the paths in the diff match the
# paths in the manifests (docker-bake.hcl, drbd/Dockerfile).
bumps = parse_bumps(`git diff --cached -U1 --relative`, hcl_vars).map do |bump|
  target = target_lookup[bump["matcher"]] || { "sourceid" => only_sourceid }
  sourceid = target["sourceid"]
  source = sources[sourceid] || {}
  transformers = source["transformers"] || []
  source_url = source.dig("spec", "url")
  source_kind = source["kind"]

  enriched = bump.merge(
    "name" => display_name(bump["matcher"]),
    "sourceid" => sourceid,
    "source_kind" => source_kind,
    "source_url" => source_url,
    "transformers" => transformers,
    "changelog_hint" => source["changelog"],
    "old_tag" => reverse_transformers(bump["old_version"], transformers),
    "new_tag" => reverse_transformers(bump["new_version"], transformers)
  )

  # Resolve the forge coordinates used for automatic changelog enrichment.
  hint = source["changelog"]
  forge = hint.is_a?(Hash) ? hint["forge"] : nil

  if (coords = action_coords(bump["matcher"]))
    enriched["github_owner"] = coords["owner"]
    enriched["github_repository"] = coords["repository"]
  elsif source_kind == "githubrelease"
    enriched["github_owner"] = source.dig("spec", "owner")
    enriched["github_repository"] = source.dig("spec", "repository")
  elsif forge == "github"
    enriched["github_owner"] = hint["owner"]
    enriched["github_repository"] = hint["repository"]
  elsif forge == "gitlab"
    enriched["gitlab_host"] = hint["host"]
    enriched["gitlab_path"] = hint["path"]
  elsif (coords = github_coords(source_url))
    enriched["github_owner"] = coords["owner"]
    enriched["github_repository"] = coords["repository"]
  elsif source_kind.to_s.start_with?("gitlab") && source.dig("spec", "owner") && source.dig("spec", "repository")
    host = (gitlab_coords(source_url) || {})["host"] || URI(source_url.to_s).host
    enriched["gitlab_host"] = host
    enriched["gitlab_path"] = "#{source.dig("spec", "owner")}/#{source.dig("spec", "repository")}"
  elsif (coords = gitlab_coords(source_url))
    enriched["gitlab_host"] = coords["host"]
    enriched["gitlab_path"] = coords["path"]
  end

  enriched
end

# Titles and commit subjects are Conventional Commits, scoped by the manifest
# that produced them (`chore(fwupd): bump fwupd ...`).
scope = File.basename(ENV.fetch("UPDATECLI_MANIFEST"), ".yaml")
if bumps.empty?
  File.write("/tmp/pr_title.txt", "chore(#{scope}): automatic version bumps")
  File.write("/tmp/commit_msg.txt", "chore(#{scope}): automatic version bumps")
  File.write("/tmp/pr_body.md", "No version metadata was collected for this update.")
  exit 0
end

token = ENV["GITHUB_TOKEN"].to_s

title_names = bumps.first(8).map { |bump| bump["name"] }
overflow = bumps.length - title_names.length
title_suffix = overflow.positive? ? " and #{overflow} more" : ""
joined_names = title_names.join(", ")
pr_title = if bumps.length == 1
             "chore(#{scope}): bump #{joined_names} to #{bumps.first["new_version"]}"
           else
             "chore(#{scope}): bump #{joined_names}#{title_suffix}"
           end

summary_lines = bumps.map do |bump|
  "- #{bump["name"]} was updated #{bump["old_version"]} -> #{bump["new_version"]}"
end

commit_msg = +"#{pr_title}\n\n"
commit_msg << summary_lines.join("\n")

body = +"## Summary\n\n"
body << summary_lines.join("\n")
body << "\n\n## Changelog\n"

bumps.each do |bump|
  body << "\n### #{bump["name"]}\n"
  body << "- Version: `#{bump["old_version"]}` -> `#{bump["new_version"]}`\n"
  changelog_lines(bump, token).each { |line| body << line }
end

File.write("/tmp/pr_title.txt", pr_title)
File.write("/tmp/commit_msg.txt", commit_msg)
File.write("/tmp/pr_body.md", body)
