#!/bin/sh
#
# Build the SLSA v1 provenance predicate for a released Hadron image.
#
# The attest job of build-multiarch-images.yml signs this predicate for each
# image index (kairos-io/kairos#215, item 1.6). BuildKit already records every
# image the build pulled, including one ghcr.io/kairos-io/hadron-sources/<pkg>
# image per source tarball. This maps each of those back to its sources.yaml
# entry, so the provenance lists the upstream tarballs with their sha256, not
# only the images that carry them.
#
# Usage:
#   source-provenance.sh deps <sources.yaml> <provenance.json>
#   source-provenance.sh predicate <deps.json>
#
# deps prints the resolved dependencies: every image the build pulled and the
# tarball behind each source image. provenance.json is the output of
#   docker buildx imagetools inspect <image>@<digest> --format '{{json .Provenance}}'
# which maps each platform to {"SLSA": <BuildKit SLSA v1 predicate>}. Set
# SOURCES_REPO to read source images from another registry.
#
# predicate wraps those dependencies in the GitHub workflow build type. GitHub
# checks these fields against the OIDC token of the job that signs, so run it
# in that job: they come from its GITHUB_* and RUNNER_ENVIRONMENT variables,
# the same values as the token claims, re-runs included.

set -eu

usage() {
	echo "usage: $0 deps <sources.yaml> <provenance.json>" >&2
	echo "       $0 predicate <deps.json>" >&2
	exit 2
}

deps() {
	sources=$1
	provenance=$2
	sources_repo=${SOURCES_REPO:-ghcr.io/kairos-io/hadron-sources}

	packages=$(mktemp)
	trap 'rm -f "$packages"' EXIT

	# One TSV row per package: name, sha256, filename, then every URL.
	# Same fixed layout the other sources.yaml readers rely on (gen-components.sh).
	awk '
		function flush() {
			if (pkg != "") {
				printf "%s\t%s\t%s", pkg, sha, file
				for (i = 1; i <= n; i++) printf "\t%s", url[i]
				printf "\n"
			}
			pkg = ""; sha = ""; file = ""; n = 0; inurls = 0
		}
		/^  [a-z0-9._-]+:$/ { flush(); pkg = $1; sub(/:$/, "", pkg); next }
		/^    sha256: / { sha = $2; inurls = 0; next }
		/^    filename: / { file = $2; inurls = 0; next }
		/^    urls:$/ { inurls = 1; next }
		inurls && /^      - / { url[++n] = $2; next }
		/^    [a-z0-9_]+:/ { inurls = 0 }
		END { flush() }
	' "$sources" >"$packages"

	jq -n \
		--slurpfile prov "$provenance" \
		--rawfile packages "$packages" \
		--arg sources_repo "$sources_repo" '
		def fail($msg): error("source-provenance: " + $msg);

		# Expand the URL placeholders the same way populate-sources.yml does.
		def expand($v):
			gsub("\\$\\{version_underscore\\}"; $v | gsub("\\."; "_"))
			| gsub("\\$\\{version_major_minor\\}"; $v | split(".")[0:2] | join("."))
			| gsub("\\$\\{version\\}"; $v);

		($packages | split("\n") | map(select(. != "") | split("\t"))
			| map({key: .[0], value: {sha256: .[1], filename: .[2], urls: .[3:]}}) | from_entries) as $pkgs
		| ($prov[0]) as $p
		| if ($p | type) != "object" or ($p | length) == 0
			then fail("provenance must map each platform to its SLSA predicate") else . end
		| [$p | to_entries[] | .key as $platform
			| (.value.SLSA // fail("\($platform): no SLSA provenance in the image"))
			| .buildDefinition.resolvedDependencies // [] | .[]]
		| unique_by(.uri) as $images
		| ("pkg:docker/" + $sources_repo + "/") as $prefix
		| [$images[].uri | select(startswith($prefix))
			| ltrimstr($prefix) | split("?")[0] | split("@")
			| if length != 2 or .[0] == "" or .[1] == "" then fail("cannot read package and version from \(.)") else . end
			| {pkg: .[0], version: .[1]}]
		| unique_by([.pkg, .version])
		| if length == 0 then fail("no \($sources_repo) image in the build provenance") else . end
		| map(. as $s | ($pkgs[$s.pkg] // fail("\($s.pkg) is in the build provenance but not in sources.yaml"))
			| if .sha256 == "" or .filename == "" or (.urls | length) == 0
				then fail("\($s.pkg): sources.yaml entry has no sha256, filename or urls") else . end
			| (.urls | map(expand($s.version))) as $urls
			| {
				name: .filename,
				uri: $urls[0],
				digest: {sha256: .sha256},
				annotations: {package: $s.pkg, version: $s.version, mirrors: $urls[1:]}
			})
		| $images + .
	'
}

predicate() {
	deps_file=$1

	for var in GITHUB_SERVER_URL GITHUB_REPOSITORY GITHUB_REPOSITORY_ID GITHUB_REPOSITORY_OWNER_ID GITHUB_REF \
		GITHUB_SHA GITHUB_EVENT_NAME GITHUB_WORKFLOW_REF GITHUB_RUN_ID GITHUB_RUN_ATTEMPT RUNNER_ENVIRONMENT; do
		eval "value=\${$var:-}"
		if [ -z "$value" ]; then
			echo "source-provenance: missing environment: $var" >&2
			exit 1
		fi
	done

	# Same shape and values as buildSLSAProvenancePredicate in @actions/attest,
	# plus the dependencies after the source commit.
	jq -n --slurpfile deps "$deps_file" '
		if ($deps[0] | type) != "array" or ($deps[0] | length) == 0
			then error("source-provenance: deps must be a non-empty list") else . end
		| ($ENV.GITHUB_SERVER_URL + "/" + $ENV.GITHUB_REPOSITORY) as $repo
		| {
			buildDefinition: {
				buildType: "https://actions.github.io/buildtypes/workflow/v1",
				externalParameters: {
					workflow: {
						ref: $ENV.GITHUB_REF,
						repository: $repo,
						path: ($ENV.GITHUB_WORKFLOW_REF | ltrimstr($ENV.GITHUB_REPOSITORY + "/") | split("@")[0])
					}
				},
				internalParameters: {
					github: {
						event_name: $ENV.GITHUB_EVENT_NAME,
						repository_id: $ENV.GITHUB_REPOSITORY_ID,
						repository_owner_id: $ENV.GITHUB_REPOSITORY_OWNER_ID,
						runner_environment: $ENV.RUNNER_ENVIRONMENT
					}
				},
				resolvedDependencies: (
					[{uri: "git+\($repo)@\($ENV.GITHUB_REF)", digest: {gitCommit: $ENV.GITHUB_SHA}}]
					+ $deps[0])
			},
			runDetails: {
				builder: {id: ($ENV.GITHUB_SERVER_URL + "/" + $ENV.GITHUB_WORKFLOW_REF)},
				metadata: {invocationId: "\($repo)/actions/runs/\($ENV.GITHUB_RUN_ID)/attempts/\($ENV.GITHUB_RUN_ATTEMPT)"}
			}
		}
	'
}

[ "$#" -ge 1 ] || usage
command=$1
shift
case "$command" in
deps)
	[ "$#" -eq 2 ] || usage
	deps "$1" "$2"
	;;
predicate)
	[ "$#" -eq 1 ] || usage
	predicate "$1"
	;;
*)
	usage
	;;
esac
