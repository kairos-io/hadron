#!/bin/sh
#
# Exercises .github/scripts/source-provenance.sh, which builds the provenance
# predicate the attest job of build-multiarch-images.yml signs for each image
# (kairos-io/kairos#215, item 1.6).
#
# The provenance must list every source tarball behind the hadron-sources
# images the build pulled, with the sha256 from sources.yaml, and the script
# must fail rather than sign a provenance that misses one. GitHub rejects a
# workflow/v1 predicate whose fields do not match the signing job's token, so
# the predicate must carry every field @actions/attest sets, from the env.

set -eu

repo_root=$(cd "$(dirname "$0")/.." && pwd)
script="$repo_root/.github/scripts/source-provenance.sh"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

failures=0

fail() {
	echo "FAIL: $1" >&2
	failures=$((failures + 1))
}

GITHUB_SERVER_URL=https://github.com
GITHUB_REPOSITORY=kairos-io/hadron
GITHUB_REPOSITORY_ID=1
GITHUB_REPOSITORY_OWNER_ID=2
GITHUB_REF=refs/tags/v1.2.3
GITHUB_SHA=0123456789abcdef0123456789abcdef01234567
GITHUB_EVENT_NAME=push
GITHUB_WORKFLOW_REF=kairos-io/hadron/.github/workflows/build-multiarch-images.yml@refs/tags/v1.2.3
GITHUB_RUN_ID=42
# A re-run of only the attest job: the predicate must say attempt 2.
GITHUB_RUN_ATTEMPT=2
RUNNER_ENVIRONMENT=github-hosted
export GITHUB_SERVER_URL GITHUB_REPOSITORY GITHUB_REPOSITORY_ID GITHUB_REPOSITORY_OWNER_ID GITHUB_REF \
	GITHUB_SHA GITHUB_EVENT_NAME GITHUB_WORKFLOW_REF GITHUB_RUN_ID GITHUB_RUN_ATTEMPT RUNNER_ENVIRONMENT

cat >"$tmp/sources.yaml" <<'EOF'
packages:
  acl:
    version_arg: ACL_VERSION
    sha256: 73c853c3d44e1f693e5a96a986f1bd19d3d0dac2c7d453e796177774bc4e5f6a
    urls:
      - https://download.savannah.gnu.org/releases/acl/acl-${version}.tar.gz
      - http://download-mirror.savannah.gnu.org/releases/acl/acl-${version}.tar.gz
    filename: acl.tar.gz
  tcl:
    version_arg: TCL_VERSION
    sha256: 1111111111111111111111111111111111111111111111111111111111111111
    urls:
      # A comment inside the list, as sources.yaml has.
      - https://example.org/tcl/${version_major_minor}/tcl-core${version_underscore}.tar.gz
    filename: tcl.tar.gz
EOF

# BuildKit provenance as `imagetools inspect --format '{{json .Provenance}}'` prints it.
provenance() {
	cat <<EOF
{
  "linux/amd64": {"SLSA": {"buildDefinition": {"resolvedDependencies": [
    {"uri": "pkg:docker/alpine@3.24.4?platform=linux%2Famd64", "digest": {"sha256": "aa"}},
    {"uri": "pkg:docker/ghcr.io/kairos-io/hadron-sources/acl@2.4.0?platform=linux%2Famd64", "digest": {"sha256": "bb"}},
    {"uri": "pkg:docker/ghcr.io/kairos-io/hadron-sources/$1?platform=linux%2Famd64", "digest": {"sha256": "cc"}}
  ]}}},
  "linux/arm64": {"SLSA": {"buildDefinition": {"resolvedDependencies": [
    {"uri": "pkg:docker/ghcr.io/kairos-io/hadron-sources/acl@2.4.0?platform=linux%2Farm64", "digest": {"sha256": "dd"}}
  ]}}}
}
EOF
}

run() {
	sh "$script" deps "$tmp/sources.yaml" "$1" >"$tmp/out.json" 2>"$tmp/err"
}

predicate() {
	sh "$script" predicate "$1" >"$tmp/predicate.json" 2>"$tmp/err"
}

# Every source image maps to its tarball once, with the placeholders expanded.
provenance 'tcl@8.6.15' >"$tmp/ok.json"
if run "$tmp/ok.json"; then
	got=$(jq -r '[.[] | select(.annotations.package) | .uri] | join(" ")' "$tmp/out.json")
	want='https://download.savannah.gnu.org/releases/acl/acl-2.4.0.tar.gz https://example.org/tcl/8.6/tcl-core8_6_15.tar.gz'
	[ "$got" = "$want" ] || fail "tarball URLs: got '$got', want '$want'"
	got=$(jq -r '[.[] | select(.annotations.package == "acl") | .digest.sha256] | join(" ")' "$tmp/out.json")
	[ "$got" = '73c853c3d44e1f693e5a96a986f1bd19d3d0dac2c7d453e796177774bc4e5f6a' ] || fail "acl sha256: got '$got'"
	got=$(jq -r '[.[] | select(.uri | startswith("pkg:docker/"))] | length' "$tmp/out.json")
	[ "$got" = 4 ] || fail "image dependencies of both platforms: got $got, want 4"
else
	fail "valid provenance rejected: $(cat "$tmp/err")"
fi

# The predicate has every field @actions/attest sets, with this job's values.
if predicate "$tmp/out.json"; then
	got=$(jq -r '.buildDefinition.resolvedDependencies[0].digest.gitCommit' "$tmp/predicate.json")
	[ "$got" = "$GITHUB_SHA" ] || fail "first dependency is not the source commit: '$got'"
	got=$(jq -r '.buildDefinition.resolvedDependencies | length' "$tmp/predicate.json")
	[ "$got" = 7 ] || fail "dependencies: got $got, want 7 (commit, 4 images, 2 tarballs)"
	got=$(jq -r '.buildDefinition.externalParameters.workflow.path' "$tmp/predicate.json")
	[ "$got" = .github/workflows/build-multiarch-images.yml ] || fail "workflow path: '$got'"
	got=$(jq -r '.buildDefinition.internalParameters.github.runner_environment' "$tmp/predicate.json")
	[ "$got" = github-hosted ] || fail "runner_environment: '$got'"
	got=$(jq -r '.runDetails.metadata.invocationId' "$tmp/predicate.json")
	[ "$got" = https://github.com/kairos-io/hadron/actions/runs/42/attempts/2 ] || fail "invocationId: '$got'"
	got=$(jq -r '.runDetails.builder.id' "$tmp/predicate.json")
	want=https://github.com/kairos-io/hadron/.github/workflows/build-multiarch-images.yml@refs/tags/v1.2.3
	[ "$got" = "$want" ] || fail "builder id: '$got'"
	got=$(jq -r '.buildDefinition.internalParameters.github | keys | join(" ")' "$tmp/predicate.json")
	want='event_name repository_id repository_owner_id runner_environment'
	[ "$got" = "$want" ] || fail "github parameters: got '$got', want '$want'"
else
	fail "predicate rejected: $(cat "$tmp/err")"
fi

# Without RUNNER_ENVIRONMENT GitHub would reject the attestation, so fail here first.
if (unset RUNNER_ENVIRONMENT; predicate "$tmp/out.json"); then
	fail "predicate without runner_environment was accepted"
fi

# A predicate with no dependencies means the deps step went wrong.
echo '[]' >"$tmp/nodeps.json"
if predicate "$tmp/nodeps.json"; then
	fail "predicate without dependencies was accepted"
fi

# A source image with no sources.yaml entry must not be signed without its tarball.
provenance 'zlib@1.3' >"$tmp/unknown.json"
if run "$tmp/unknown.json"; then
	fail "source image missing from sources.yaml was accepted"
fi

# No source image at all means the provenance is not the one we expect.
echo '{"linux/amd64": {"SLSA": {"buildDefinition": {"resolvedDependencies": []}}}}' >"$tmp/empty.json"
if run "$tmp/empty.json"; then
	fail "provenance without source images was accepted"
fi

# An image without provenance must fail, not produce an empty dependency list.
echo '{"linux/amd64": {}}' >"$tmp/noslsa.json"
if run "$tmp/noslsa.json"; then
	fail "platform without SLSA provenance was accepted"
fi

if [ "$failures" -ne 0 ]; then
	echo "$failures failure(s)" >&2
	exit 1
fi
echo "source-provenance: ok"
