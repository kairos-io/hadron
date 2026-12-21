# frozen_string_literal: true

# Checks that keep the layers directory and its workflows honest: the parts
# nothing would turn red on its own. Ported from the workflow policy test of
# kairos-io/hadron-layers (.github/workflows/build_test.sh), for the checks that
# still apply here, and extended with the ones that keep the layers out of the
# Hadron build.
#
#   ruby layers/tests/layers_policy_test.rb
#
# It reads YAML and HCL text only: no docker, no network. The shell sources
# of the bump manifests are run, with their downloads stubbed out.

require "minitest/autorun"
require "open3"
require "tmpdir"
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

  # layers-ci is a required check, so pull requests and the merge queue run the
  # workflow every time and its changes job decides whether the layers are
  # built. That file filter is tested by `make test-layers-changed`.
  def test_layers_workflow_triggers
    on = triggers("layers.yml")
    assert_equal ["layers/**", ".github/workflows/layers.yml"], on.dig("push", "paths")
    assert on.key?("pull_request"), "layers.yml must run on pull requests"
    assert_nil on.dig("pull_request", "paths"), "a path filter on pull_request leaves the required layers-ci check pending"
    assert on.key?("merge_group"), "layers.yml must run in the merge queue, or the required layers-ci check never reports there"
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

  # Both autobumpers put their pull request on the org QA board, and the
  # auto-merge job takes the branches of both. The layers bumps once got
  # neither, and sat outside the board and the queue.
  def test_both_autobumpers_feed_the_qa_board_and_automerge
    %w[autobumper.yml layers-autobumper.yml].each do |name|
      text = File.read(File.join(WORKFLOWS, name))
      assert_includes text, "gh project item-add 1 --owner kairos-io", "#{name} does not add its pull request to the org board"
      assert_includes text, "--single-select-option-id 3f5385f2", "#{name} does not put its pull request in the QA column"
    end
    condition = workflow("automerge.yml").dig("jobs", "automerge", "if")
    ["startsWith(github.event.pull_request.head.ref, 'bumps-')",
     "startsWith(github.event.pull_request.head.ref, 'layers-bumps-')"].each do |want|
      assert_includes condition, want, "automerge.yml does not match #{want}"
    end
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

  # ---- A kernel module that is published loads where it is meant to.

  # A module that builds is not a module that loads. Each kernel build is
  # booted on the Hadron release it is for (scripts/kernel-load-test), so its
  # target has to hand the Dockerfile that release and the test scripts.
  def test_kernel_layers_are_load_tested_on_their_hadron_release
    kernel_layers.each do |layer|
      body = targets.fetch(layer)
      ["HADRON_VERSION           = k.hadron", 'kernel-load-test = "scripts/kernel-load-test"'].each do |want|
        assert_includes body, want, "kernel-module layer '#{layer}' is not load tested: its target lacks #{want}"
      end
      dockerfile = File.read(File.join(LAYERS, layer, "Dockerfile"))
      assert_match(/^RUN sh boot\.sh "\$\{TARGETARCH\}" /, dockerfile, "#{layer}/Dockerfile does not boot the module")
      assert_match(%r{^COPY --from=load-test /load-test/result }, dockerfile,
                   "the test stage of #{layer}/Dockerfile must depend on the load test, or the test target skips it")
    end
  end

  # A Hadron kernel under Secure Boot loads only modules signed with the key
  # it trusts, so each kernel build signs with the key it is given and its
  # build tree keeps the kernel's own signing settings.
  def test_kernel_layers_sign_their_modules
    kernel_layers.each do |layer|
      assert_includes targets.fetch(layer), "MODULE_SIGNING_CERT_FPR  = MODULE_SIGNING_CERT_FPR",
                      "kernel-module layer '#{layer}' does not get the signing key fingerprint"
      dockerfile = File.read(File.join(LAYERS, layer, "Dockerfile"))
      assert_includes dockerfile, "--mount=type=secret,id=module-signing-key", "#{layer}/Dockerfile does not read the signing key"
      refute_match(/--disable\s+MODULE_SIG/, dockerfile, "#{layer}/Dockerfile must not switch module signing off")
      # The arm64 config of an older Hadron kernel (7.3.0) has CONFIG_MODULE_SIG_ALL off, and then
      # modules_install installs the module unsigned whatever key it is given.
      assert_includes dockerfile, "CONFIG_MODULE_SIG_ALL=y CONFIG_MODULE_SIG_KEY=", "#{layer}/Dockerfile does not force module signing on"
    end
  end

  # The kernel source comes from the image Hadron republishes it as, checked
  # there, and not from kernel.org at build time.
  def test_kernel_layers_take_the_kernel_source_from_hadron_sources
    kernel_layers.each do |layer|
      dockerfile = File.read(File.join(LAYERS, layer, "Dockerfile"))
      # A kernel with no patch number (7.3) is tagged 7.3 there, KERNEL_VERSION says 7.3.0.
      assert_includes dockerfile, "FROM ${SOURCES_REPO}/linux:${KERNEL_VERSION%.0} AS linux-download"
      refute_match(/kernel\.org/, dockerfile.gsub(/^\s*#.*$/, ""), "#{layer}/Dockerfile downloads from kernel.org")
    end
  end

  # Outside a pull request a kernel build is published, so it must be signed
  # with the release key and never with the public CI key.
  def test_published_kernel_builds_need_the_release_key
    build = workflow("layers.yml").dig("jobs", "build")
    assert_equal "${{ github.event_name != 'pull_request' && matrix.kernel != '' && 'module-signing' || '' }}", build["environment"]
    select = build["steps"].find { |s| s["uses"] == "./.github/actions/module-signing-key" }
    refute_nil select, "the build job of layers.yml does not select a module signing key"
    assert_equal "matrix.kernel != ''", select["if"]
    assert_equal "${{ github.event_name != 'pull_request' }}", select.dig("with", "required")
    assert_equal "${{ github.event_name != 'pull_request' && secrets.MODULE_SIGNING_KEY || '' }}", select.dig("with", "key")
    bakes = build["steps"].select { |s| s["uses"].to_s.start_with?("docker/bake-action@") }
    assert_equal 2, bakes.length
    bakes.each do |step|
      assert_equal "${{ steps.modsign.outputs.fingerprint }}", step.dig("env", "MODULE_SIGNING_CERT_FPR"), step["name"]
      assert_includes step.dig("with", "set"), "*.secrets=id=module-signing-key,src={0}", step["name"]
    end
  end

  # ---- Somebody is told when the layers of a release need a person.

  # The kernel job posts the pull request it opened, the coverage job posts
  # when the layers are late, and each posts when it fails. The webhook goes
  # to those two steps and to nothing else in the layers workflows, and a post
  # that does not get through is a warning.
  def test_release_workflow_tells_slack
    jobs = workflow("layers-release.yml")["jobs"]
    kernel = jobs.dig("kernel", "steps")
    open = kernel.find { |s| s["id"] == "pr" }
    refute_nil open, "no step with the id pr opens the pull request"
    assert_includes open["run"], 'echo "url=${url}" >> "$GITHUB_OUTPUT"'
    assert_equal "Tell Slack", kernel.last["name"]
    assert_equal "${{ failure() || steps.pr.outputs.url != '' }}", kernel.last["if"]
    assert_equal "${{ steps.pr.outputs.url }}", kernel.last.dig("env", "PR_URL")

    coverage = jobs.dig("coverage", "steps")
    check = coverage.find { |s| s["id"] == "check" }
    refute_nil check, "no step with the id check runs the coverage script"
    assert_includes check["run"], "scripts/release-coverage.rb"
    assert_equal "Tell Slack", coverage.last["name"]
    assert_equal "failure()", coverage.last["if"]
    assert_equal "${{ steps.check.outputs.slack_text }}", coverage.last.dig("env", "MISSING")

    posting = []
    %w[layers.yml layers-release.yml layers-autobumper.yml layers-canary.yml].each do |name|
      refute workflow(name).fetch("env", {}).key?("SLACK_RELEASE_WEBHOOK"), "#{name} gives the webhook to every job"
      workflow(name)["jobs"].each do |id, job|
        refute job.fetch("env", {}).key?("SLACK_RELEASE_WEBHOOK"), "#{name} #{id} gives the webhook to every step"
        job.fetch("steps", []).each do |step|
          next unless step.fetch("env", {}).key?("SLACK_RELEASE_WEBHOOK")

          posting << "#{name} #{id}"
          assert_equal "Tell Slack", step["name"], "#{name} #{id}"
          assert_equal "${{ secrets.SLACK_RELEASE_WEBHOOK }}", step.dig("env", "SLACK_RELEASE_WEBHOOK")
          assert_includes step["run"], "if ! curl -fsS -X POST", "#{name} #{id}: a failed post would fail the job"
          assert_includes step["run"], 'if [ -z "${SLACK_RELEASE_WEBHOOK:-}" ]; then', "#{name} #{id}"
        end
      end
    end
    assert_equal ["layers-release.yml kernel", "layers-release.yml coverage", "layers-canary.yml canary"], posting
  end

  # The canary builds the kernel-module layers against the Hadron main build.
  # It must stay a test: nothing published, no registry login, no release key,
  # and the layers.yml smoke test (the `test` stage) as its only build.
  def test_canary_workflow_only_tests
    canary = workflow("layers-canary.yml")
    assert_equal %w[workflow_dispatch workflow_run], canary.fetch(true) { canary.fetch("on") }.keys.sort
    assert_equal({ "contents" => "read" }, canary["permissions"])
    assert_equal ["main"], canary.dig(true, "workflow_run", "branches") || canary.dig("on", "workflow_run", "branches")

    job = canary.dig("jobs", "canary")
    assert_nil job["environment"], "the canary runs in no environment: it never gets the release key"
    assert_nil job["permissions"], "the canary gets the read-only token of the workflow"
    steps = job.fetch("steps")
    refute(steps.any? { |step| step["uses"].to_s.start_with?("docker/login-action") }, "the canary logs in to no registry")

    bake = steps.find { |step| step["uses"].to_s.start_with?("docker/bake-action") }
    refute_nil bake, "the canary has no bake step"
    assert_equal "kernel_modules", bake.dig("with", "targets")
    assert_equal false, bake.dig("with", "push")
    set = bake.dig("with", "set")
    %w[*.target=test *.output=type=cacheonly *.platform=linux/amd64].each { |line| assert_includes set, line }

    modsign = steps.find { |step| step["id"] == "modsign" }
    assert_equal "./.github/actions/module-signing-key", modsign["uses"]
    assert_nil modsign["with"], "the canary signs with the public CI key: no key and nothing required"
    assert_includes steps.first.dig("with", "ref"), "main"
  end

  # ---- Publishing: what a failed step leaves behind.

  def step_names(job)
    job.fetch("steps").map { |s| s["name"] }
  end

  # The merge job tags the image from the digests, and the next run skips an
  # image that carries its recipe label. A sysext that failed to push must
  # leave no digest behind, or the layer is never built again.
  def test_digests_are_handed_over_after_the_sysext_is_pushed
    names = step_names(workflow("layers.yml").dig("jobs", "build"))
    push = names.index("Push sysext artifact")
    refute_nil push, "no step pushes the sysext"
    %w[Export\ digest Upload\ digest].each do |name|
      assert_operator names.index(name), :>, push, "#{name} runs before the sysext is pushed"
    end
  end

  # The plain image tag follows the newest kernel build even when that build
  # was published earlier. The plain sysext tags have to follow it too.
  def test_plain_sysext_tag_follows_the_plain_image_tag
    steps = workflow("layers.yml").dig("jobs", "merge", "steps")
    move = steps.find { |s| s["name"] == "Point the plain sysext tag at the newest kernel build" }
    refute_nil move, "the merge job does not move the plain sysext tags"
    assert_includes move["if"], "!matrix.build"
    assert_includes move["if"], "sysext_skip_layers"
    assert_includes move["run"], 'oras tag "${REGISTRY}/sysext/${LAYER}:${TAG}-${arch}" "${VERSION}-${arch}"'
  end

  # The AuroraBoot that makes the sysexts is named in publishing.yaml, where
  # layer-matrix.rb puts it into the recipe.
  def test_sysext_tool_is_named_once
    layers_yml = File.read(File.join(WORKFLOWS, "layers.yml"))
    refute_match(%r{quay\.io/kairos/auroraboot}, layers_yml, "layers.yml names the AuroraBoot image itself")
    assert_includes layers_yml, "AURORABOOT_IMAGE: ${{ needs.discover.outputs.auroraboot_image }}"
    tool = YAML.safe_load_file(File.join(LAYERS, "publishing.yaml")).dig("publishing", "sysext", "tool")
    assert_match(%r{\Aquay\.io/kairos/auroraboot:v\d+\.\d+\.\d+\z}, tool)
  end

  # The coverage check is the one that says the layers are still missing a
  # day later, so it also runs when the kernel job failed after reading the
  # kernel. A branch without a pull request gets its pull request.
  def test_coverage_runs_when_the_kernel_job_failed
    coverage = workflow("layers-release.yml").dig("jobs", "coverage")
    assert_includes coverage["if"], "!cancelled()"
    assert_includes coverage["if"], "needs.kernel.outputs.kernel != ''"
    open = workflow("layers-release.yml").dig("jobs", "kernel", "steps").find { |s| s["id"] == "pr" }
    assert_includes open["run"], "gh pr list", "a branch that exists is not checked for its pull request"
  end

  # A layer whose kernel range excludes the kernel of main has no target, so
  # the build leaves it out and stays green: the canary says so itself.
  def test_canary_names_the_layers_left_out
    steps = workflow("layers-canary.yml").dig("jobs", "canary", "steps")
    gaps = steps.find { |s| s["id"] == "gaps" }
    refute_nil gaps, "the canary does not look for layers left out"
    assert_includes gaps["run"], "scripts/canary-gaps.rb"
    slack = steps.last
    assert_equal "Tell Slack", slack["name"]
    assert_includes slack["if"], "steps.gaps.outputs.slack_text"
    assert_equal "${{ steps.gaps.outputs.slack_text }}", slack.dig("env", "GAPS")
  end

  # The canary builds against the `main` images, so it reads the kernel of the
  # commit those images were built from (their revision label), not the kernel
  # in the Dockerfile of main now: a kernel bump merged during a main build is
  # in main already while the images still ship the old kernel.
  def test_canary_reads_the_kernel_of_the_main_images
    plan = workflow("layers-canary.yml").dig("jobs", "plan", "steps")
    checkout = plan.first
    assert_equal 0, checkout.dig("with", "fetch-depth"), "the commit of the images is not in a shallow clone"
    read = plan.find { |s| s["id"] == "main" }
    assert_includes read["run"], "org.opencontainers.image.revision"
    assert_includes read["run"], "hadron-toolchain:main"
    assert_includes read["run"], 'git show "${revision}:Dockerfile"'
    refute_includes read["run"], "../Dockerfile", "the kernel is read from the Dockerfile of main, not of the images' commit"
  end

  # The Hadron site builds the catalog of the layers (releases.json, the
  # default extension catalog of Kairos) from the published packages. A failed
  # build must not fail the site: gen-external.sh then fetches the page of
  # hadron-layers as before.
  def test_pages_workflow_builds_the_layers_catalog
    pages = workflow("gh-pages.yml")
    assert_equal "read", pages.dig("permissions", "packages"), "the catalog reads the versions of the layer packages"
    steps = pages.dig("jobs", "deploy", "steps")
    names = steps.map { |s| s["name"] }
    build = steps.find { |s| s["name"] == "Build the layers catalog" }
    refute_nil build, "gh-pages.yml does not build the layers catalog"
    assert_equal true, build["continue-on-error"], "a failed catalog must not fail the whole site"
    assert_equal "./layers", build["working-directory"]
    assert_includes build["run"], "scripts/kernels.rb override"
    assert_includes build["run"], "./site/build-data.sh ../docs/static/layers/releases.json"
    assert_includes build["run"], "cp site/index.html ../docs/static/layers/index.html"
    assert_includes pages.dig(true, "workflow_run", "workflows") || pages.dig("on", "workflow_run", "workflows"), "Build and push layer images"
    assert_operator names.index("Build the layers catalog"), :<, names.index("Fetch firmware + layers snapshots")
    external = File.read(File.join(REPO, "hack", "gen-external.sh"))
    assert_includes external, "docs/static/layers/releases.json"
    assert_includes external, 'fetch "$LAYERS_URL"', "gen-external.sh has no fallback to the page of hadron-layers"
  end

  # ---- The bump manifests.

  def manifests
    Dir.glob(File.join(LAYERS, "updatecli.d", "*.yaml")).sort.to_h { |f| [File.basename(f, ".yaml"), YAML.safe_load_file(f)] }
  end

  # updatecli takes what a shell source prints as the new value. A source that
  # prints something after a failed download, the checksum of an empty file
  # say, writes it into the Dockerfile. Run each one with git, curl and wget
  # replaced by stubs that fail: it has to fail too, and print nothing.
  def test_shell_sources_fail_when_the_download_fails
    Dir.mktmpdir("layers-policy") do |bin|
      %w[git curl wget].each do |tool|
        File.write(File.join(bin, tool), "#!/bin/sh\nexit 1\n")
        File.chmod(0o755, File.join(bin, tool))
      end
      count = 0
      manifests.each do |name, manifest|
        manifest.fetch("sources", {}).each do |source, definition|
          next unless definition["kind"] == "shell"

          command = definition.dig("spec", "command").gsub(/\{\{[^}]*\}\}/, "0.0.0")
          out, status = Open3.capture2({ "PATH" => "#{bin}:#{ENV.fetch("PATH")}" }, "sh", "-c", command, err: File::NULL)
          count += 1
          refute status.success?, "updatecli.d/#{name}.yaml source #{source} exits 0 when its download fails"
          assert_empty out, "updatecli.d/#{name}.yaml source #{source} prints a value when its download fails"
        end
      end
      assert_operator count, :>=, 3, "found #{count} shell sources in layers/updatecli.d, expected the zfs and drbd ones at least"
    end
  end

  # A Dockerfile that pins FOO_SHA256 next to FOO_VERSION fails its build when
  # only the version is bumped, so a manifest that bumps one bumps the other.
  def test_a_bumped_version_takes_its_checksum_along
    manifests.each do |name, manifest|
      targets = manifest.fetch("targets", {}).values.select { |t| t["kind"] == "dockerfile" }
      targets.each do |target|
        matcher = target.dig("spec", "instruction", "matcher").to_s
        next unless matcher.end_with?("_VERSION")

        file = target.dig("spec", "file")
        checksum = matcher.sub(/_VERSION\z/, "_SHA256")
        next unless File.read(File.join(LAYERS, file)).match?(/^ARG #{checksum}=/)

        assert(targets.any? { |t| t.dig("spec", "file") == file && t.dig("spec", "instruction", "matcher") == checksum },
               "updatecli.d/#{name}.yaml bumps #{matcher} in #{file} but not #{checksum}, so the bump cannot build")
      end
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

  # The sysext of a layer is made from the last layer of its image and from
  # nothing else (AuroraBoot sysext, sdk/sysext in kairos-io/kairos). A final
  # stage with two COPY lines makes two image layers, and everything the first
  # one carries is missing from the sysext. drbd and zfs shipped without their
  # kernel module that way.
  def test_final_stage_is_one_image_layer
    layer_dirs.each do |layer|
      dockerfile = File.read(File.join(LAYERS, layer, "Dockerfile"))
      stage = dockerfile[/^FROM scratch AS default\n(.*?)(?=^FROM |\z)/m, 1]
      refute_nil stage, "#{layer}/Dockerfile has no 'FROM scratch AS default' stage"
      copies = stage.lines.grep(/^\s*(COPY|ADD|RUN)\b/)
      assert_equal 1, copies.length,
                   "the default stage of #{layer}/Dockerfile makes #{copies.length} image layers, and the sysext only gets the last one: merge them in an earlier stage and COPY once"
    end
  end

  def test_status_labels_are_known
    BAKE.scan(/"io\.kairos\.hadron\.layer\.status"\s*=\s*"([^"]*)"/).flatten.each do |status|
      assert_includes %w[stable beta alpha], status
    end
  end
end
