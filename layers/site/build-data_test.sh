#!/usr/bin/env bash
## Test layers/site/build-data.sh with docker and gh replaced by stubs.
##   bash layers/site/build-data_test.sh

set -euo pipefail

layers_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT
mkdir -p "$test_dir/bin"

# git is one target. drbd has a target per kernel and zfs one: the layers are
# the directories (context) the targets build.
cat > "$test_dir/bin/docker" <<'EOF'
#!/usr/bin/env bash
case "$*" in
  *"imagetools inspect"*)
    # Labels of one published tag, the way the registry returns them.
    case "$*" in
      */git:2.55.0*) echo '{"linux/amd64":{"config":{"Labels":{"io.kairos.hadron.layer.hadron-compat":">=0.6.1","io.kairos.hadron.layer.kernel-compat":"7.3.x"}}}}' ;;
      */git:2.54.0*) echo '{"linux/amd64":{"config":{"Labels":{"org.opencontainers.image.base.name":"ghcr.io/kairos-io/hadron-toolchain:v0.6.1"}}}}' ;;
      */git:2.53.0*) echo '{"linux/amd64":{"config":{"Labels":{"org.opencontainers.image.base.name":"ghcr.io/kairos-io/hadron-toolchain:main"}}}}' ;;
      */git:2.52.0*) echo '{"linux/amd64":{"config":{"Labels":{"org.opencontainers.image.base.name":"ghcr.io/kairos-io/hadron-toolchain:v0.5.0"}}}}' ;;
      */drbd:9.3.5-k7.3.8*|*/drbd:9.3.5\ *) echo '{"linux/amd64":{"config":{"Labels":{"io.kairos.hadron.layer.kernel-compat":"7.3.8"}}}}' ;;
      */drbd:9.3.5-k7.3.7*) echo '{"linux/amd64":{"config":{"Labels":{"io.kairos.hadron.layer.kernel-compat":"7.3.7"}}}}' ;;
      */drbd:9.3.4*) echo '{"linux/amd64":{"config":{"Labels":{"org.opencontainers.image.base.name":"ghcr.io/kairos-io/hadron-toolchain:v0.5.0"}}}}' ;;
      *) echo '{}' ;;
    esac
    ;;
  *"--list"*)
    echo '[{"name":"KERNEL_LAYERS","value":"{\"drbd\":\"*\",\"zfs\":\"<= 7.3.x\"}"}]'
    ;;
  *"--print"*)
    cat <<'JSON'
{"target":{
 "git":{"context":"git","args":{"HADRON_TOOLCHAIN_VERSION":"v1.2.3"},"labels":{"org.opencontainers.image.title":"git","org.opencontainers.image.description":"Git","org.opencontainers.image.source":"https://github.com/kairos-io/hadron","io.kairos.hadron.layer.support":"community","io.kairos.hadron.layer.status":"beta","io.kairos.hadron.layer.hadron-compat":">=0.6.1"},"tags":["ghcr.io/kairos-io/hadron-layers/git:latest"]},
 "drbd-k7-3-8":{"context":"drbd","args":{"HADRON_TOOLCHAIN_VERSION":"v1.2.3"},"labels":{"org.opencontainers.image.title":"drbd","org.opencontainers.image.description":"DRBD","io.kairos.hadron.layer.kernel-compat":"7.3.8"},"tags":["ghcr.io/kairos-io/hadron-layers/drbd:9.3.5-k7.3.8","ghcr.io/kairos-io/hadron-layers/drbd:9.3.5"]},
 "drbd-k7-3-7":{"context":"drbd","args":{"HADRON_TOOLCHAIN_VERSION":"v1.2.2"},"labels":{"org.opencontainers.image.title":"drbd","org.opencontainers.image.description":"DRBD","io.kairos.hadron.layer.kernel-compat":"7.3.7"},"tags":["ghcr.io/kairos-io/hadron-layers/drbd:9.3.5-k7.3.7"]},
 "zfs-k7-3-7":{"context":"zfs","args":{"HADRON_TOOLCHAIN_VERSION":"v1.2.2"},"labels":{"org.opencontainers.image.title":"zfs","org.opencontainers.image.description":"ZFS"},"tags":["ghcr.io/kairos-io/hadron-layers/zfs:2.4.5-k7.3.7"]}
}}
JSON
    ;;
  *) echo "unexpected docker invocation: $*" >&2; exit 2 ;;
esac
EOF

cat > "$test_dir/bin/gh" <<'EOF'
#!/usr/bin/env bash
case "$*" in
  *hadron-layers%2Fgit/versions*)
    echo '[{"name":"sha256:layergit","created_at":"2026-08-01T00:00:00Z","metadata":{"container":{"tags":["2.55.0","latest","main"]}}},{"name":"sha256:layergit54","created_at":"2026-07-01T00:00:00Z","metadata":{"container":{"tags":["2.54.0"]}}},{"name":"sha256:layergit53","created_at":"2026-06-01T00:00:00Z","metadata":{"container":{"tags":["2.53.0"]}}},{"name":"sha256:layergit52","created_at":"2026-05-01T00:00:00Z","metadata":{"container":{"tags":["2.52.0"]}}},{"name":"sha256:prbuild","created_at":"2026-08-04T00:00:00Z","metadata":{"container":{"tags":["pr-967","sha-0ae01f5"]}}}]' ;;
  *hadron-layers%2Fdrbd/versions*)
    echo '[{"name":"sha256:drbd8","created_at":"2026-08-03T00:00:00Z","metadata":{"container":{"tags":["9.3.5-k7.3.8","9.3.5"]}}},{"name":"sha256:drbd7","created_at":"2026-08-02T00:00:00Z","metadata":{"container":{"tags":["9.3.5-k7.3.7"]}}},{"name":"sha256:drbd4","created_at":"2026-07-02T00:00:00Z","metadata":{"container":{"tags":["9.3.4"]}}},{"name":"sha256:drbd3","created_at":"2026-06-02T00:00:00Z","metadata":{"container":{"tags":["9.3.3"]}}}]' ;;
  *hadron-layers%2Fzfs/versions*)
    exit 1 ;;
  *hadron-layers%2Fsysext%2Fgit/versions*)
    echo '[{"name":"sha256:amd64manifest","created_at":"2026-08-02T00:00:00Z","metadata":{"container":{"tags":["2.55.0-amd64","unrelated"]}}},{"name":"sha256:arm64manifest","created_at":"2026-08-02T00:00:00Z","metadata":{"container":{"tags":["2.55.0-arm64","2.55.0-s390x"]}}},{"name":"sha256:othermanifest","created_at":"2026-08-02T00:00:00Z","metadata":{"container":{"tags":["9.9.9-amd64"]}}}]' ;;
  *hadron-layers%2Fsysext%2Fdrbd/versions*)
    echo '[{"name":"sha256:drbd8amd64","created_at":"2026-08-03T00:00:00Z","metadata":{"container":{"tags":["9.3.5-k7.3.8-amd64"]}}}]' ;;
  *hadron-layers%2Fsysext%2Fzfs/versions*)
    exit 1 ;;
  *) echo "unexpected gh invocation: $*" >&2; exit 2 ;;
esac
EOF
# The Dockerfile of a Hadron release names its kernel.
cat > "$test_dir/bin/curl" <<'EOF'
#!/usr/bin/env bash
case "$*" in
  *hadron/v0.5.0/Dockerfile) echo "ARG KERNEL_VERSION=7.2.11" ;;
  *) exit 22 ;;
esac
EOF
chmod +x "$test_dir/bin/docker" "$test_dir/bin/gh" "$test_dir/bin/curl"

# drbd 9.3.3 has no label: the backfill file names its kernel series. git 2.54.0
# is in the backfill file too, but git has no kernel module, so it is ignored.
echo '{"drbd":{"9.3.3":"7.1.x"},"git":{"2.54.0":"7.9.x"}}' > "$test_dir/backfill.json"

output="$test_dir/releases.json"
(cd "$layers_dir" && BACKFILL="$test_dir/backfill.json" PATH="$test_dir/bin:$PATH" REPO=kairos-io/hadron ./site/build-data.sh "$output")

check() { jq -e "$1" "$output" >/dev/null || { echo "FAILED: $1" >&2; exit 1; }; }

# One layer per directory, not one per bake target.
check '[.layers[].name] == ["drbd", "git", "zfs"]'

# A kernel build keeps its kernel, a plain tag has none, and the layer's range
# comes from KERNEL_LAYERS.
check '(.layers[] | select(.name == "drbd") | .tags | map({tag, kernel}) | sort_by(.tag)) == [{"tag":"9.3.3","kernel":null},{"tag":"9.3.4","kernel":null},{"tag":"9.3.5","kernel":null},{"tag":"9.3.5-k7.3.7","kernel":"7.3.7"},{"tag":"9.3.5-k7.3.8","kernel":"7.3.8"}]'
check '(.layers[] | select(.name == "drbd") | .latest) == "9.3.5"'
check '(.layers[] | select(.name == "zfs") | .kernel_compat) == "<= 7.3.x"'

# Compat is per tag. A tag with the label keeps it, an older tag without one
# gets the backfilled series, else the kernel series of the Hadron release its
# toolchain base names, and a tag with neither makes no claim. The layer
# carries the compat of its latest tag, and falls back to the KERNEL_LAYERS
# range (zfs above) only when nothing is published.
check '(.layers[] | select(.name == "git") | .tags[] | select(.tag == "2.55.0") | [.hadron_compat, .kernel_compat]) == [">=0.6.1", "7.3.x"]'
# A layer without a kernel module makes no kernel claim unless its image says
# so: the kernel of the Hadron release it was built next to is not a
# requirement, and neither is the backfill file.
check '(.layers[] | select(.name == "git") | .tags[] | select(.tag == "2.54.0") | .kernel_compat) == "*"'
check '(.layers[] | select(.name == "git") | .tags[] | select(.tag == "2.52.0") | .kernel_compat) == "*"'
check '(.layers[] | select(.name == "git") | .tags[] | select(.tag == "2.53.0") | [.hadron_compat, .kernel_compat]) == ["*", "*"]'
check '(.layers[] | select(.name == "git") | [.hadron_compat, .kernel_compat]) == [">=0.6.1", "7.3.x"]'
# A kernel-module layer falls back to the backfill file (9.3.3), else to the
# kernel series of the Hadron release its toolchain base names (9.3.4).
check '(.layers[] | select(.name == "drbd") | .tags | map({tag, kernel_compat}) | sort_by(.tag)) == [{"tag":"9.3.3","kernel_compat":"7.1.x"},{"tag":"9.3.4","kernel_compat":"7.2.x"},{"tag":"9.3.5","kernel_compat":"7.3.8"},{"tag":"9.3.5-k7.3.7","kernel_compat":"7.3.7"},{"tag":"9.3.5-k7.3.8","kernel_compat":"7.3.8"}]'
check '(.layers[] | select(.name == "drbd") | .kernel_compat) == "7.3.8"'

# Sysext artifacts are matched to the tag they were pushed with, kernel build
# included, and unrelated tags stay out.
check '(.layers[] | select(.name == "git") | .tags[] | select(.tag == "2.55.0") | .sysext) == {"amd64":{"oci":"ghcr.io/kairos-io/hadron-layers/sysext/git@sha256:amd64manifest"},"arm64":{"oci":"ghcr.io/kairos-io/hadron-layers/sysext/git@sha256:arm64manifest"}}'
check '(.layers[] | select(.name == "drbd") | .tags[] | select(.tag == "9.3.5-k7.3.8") | .sysext) == {"amd64":{"oci":"ghcr.io/kairos-io/hadron-layers/sysext/drbd@sha256:drbd8amd64"}}'
check '(.layers[] | select(.name == "drbd") | .tags[] | select(.tag == "9.3.5-k7.3.7") | .sysext) == {}'
# Only release tags are in the catalog: no latest, main, pull request or commit.
check '[.layers[].tags[].tag | select(test("^[0-9]+(\\.[0-9]+)*(-k[0-9.]+)?$") | not)] == []'
if grep -qE 'unrelated|s390x|othermanifest' "$output"; then
  echo "unrelated sysext tags leaked into releases.json" >&2
  exit 1
fi

# The labels ride along: a missing one means no claim.
check '(.layers[] | select(.name == "git") | [.support, .status, .hadron_compat, .source]) == ["community","beta",">=0.6.1","https://github.com/kairos-io/hadron"]'
check '(.layers[] | select(.name == "drbd") | [.support, .status, .hadron_compat]) == ["official","stable","*"]'
check '(.layers[] | select(.name == "zfs") | .tags) == []'
check '.repo == "kairos-io/hadron"'

# A token that cannot read any package must not produce a catalog.
cat > "$test_dir/bin/gh" <<'EOF'
#!/usr/bin/env bash
exit 1
EOF
if (cd "$layers_dir" && PATH="$test_dir/bin:$PATH" REPO=kairos-io/hadron ./site/build-data.sh "$test_dir/empty.json") 2>/dev/null; then
  echo "an empty catalog was written" >&2
  exit 1
fi
[[ ! -e "$test_dir/empty.json" ]] || { echo "an empty catalog file was left behind" >&2; exit 1; }

echo "build-data tests passed"
