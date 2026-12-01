#!/bin/sh
#
# Exercises .github/scripts/source-provenance.sh, which builds the provenance
# predicate the attest job of build-multiarch-images.yml signs for each image
# (kairos-io/kairos#215, item 1.6).
#
# The provenance must list every source tarball behind the hadron-sources
# images the build pulled, with the sha256 from sources.yaml, and the script
# must fail rather than sign a provenance that misses one.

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
GITHUB_RUN_ATTEMPT=1
export GITHUB_SERVER_URL GITHUB_REPOSITORY GITHUB_REPOSITORY_ID GITHUB_REPOSITORY_OWNER_ID GITHUB_REF \
	GITHUB_SHA GITHUB_EVENT_NAME GITHUB_WORKFLOW_REF GITHUB_RUN_ID GITHUB_RUN_ATTEMPT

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
	sh "$script" "$tmp/sources.yaml" "$1" >"$tmp/out.json" 2>"$tmp/err"
}

# Every source image maps to its tarball once, with the placeholders expanded.
provenance 'tcl@8.6.15' >"$tmp/ok.json"
if run "$tmp/ok.json"; then
	got=$(jq -r '[.buildDefinition.resolvedDependencies[] | select(.annotations.package) | .uri] | join(" ")' "$tmp/out.json")
	want='https://download.savannah.gnu.org/releases/acl/acl-2.4.0.tar.gz https://example.org/tcl/8.6/tcl-core8_6_15.tar.gz'
	[ "$got" = "$want" ] || fail "tarball URLs: got '$got', want '$want'"
	got=$(jq -r '[.buildDefinition.resolvedDependencies[] | select(.annotations.package == "acl") | .digest.sha256] | join(" ")' "$tmp/out.json")
	[ "$got" = '73c853c3d44e1f693e5a96a986f1bd19d3d0dac2c7d453e796177774bc4e5f6a' ] || fail "acl sha256: got '$got'"
	got=$(jq -r '.buildDefinition.resolvedDependencies[0].digest.gitCommit' "$tmp/out.json")
	[ "$got" = "$GITHUB_SHA" ] || fail "first dependency is not the source commit: '$got'"
	got=$(jq -r '[.buildDefinition.resolvedDependencies[] | select(.uri | startswith("pkg:docker/"))] | length' "$tmp/out.json")
	[ "$got" = 4 ] || fail "image dependencies of both platforms: got $got, want 4"
	got=$(jq -r '.buildDefinition.externalParameters.workflow.path' "$tmp/out.json")
	[ "$got" = .github/workflows/build-multiarch-images.yml ] || fail "workflow path: '$got'"
else
	fail "valid provenance rejected: $(cat "$tmp/err")"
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
