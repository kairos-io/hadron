#!/usr/bin/env bash
## Build releases.json, the catalog of the published layers. Run it from the
## layers directory.
##
##   REPO=kairos-io/hadron ./site/build-data.sh [output_file]
##
## Kairos reads this file as its default extension catalog, and the components
## page of the Hadron site lists the layers from it. It is built from what is
## published, so it needs no layer to be built in the same run: the Pages
## workflow (.github/workflows/gh-pages.yml) runs it every two hours.
##
## The layers come from docker-bake.hcl (`docker buildx bake --print`), so the
## titles, descriptions and labels stay where the build reads them. The kernel
## list for the kernel-module layers is written first with
## `ruby scripts/kernels.rb override`. A layer is a directory, and a
## kernel-module layer has one bake target per kernel, so the targets are
## grouped by the directory they build. The version history of each image comes
## from the GitHub Packages API, so GH_TOKEN needs `read:packages`.
##
## The script fails when it finds no published tag at all: that is a token that
## cannot read the packages, and a catalog without a tag would replace a good
## one.
##
## Output shape:
##   {
##     "generated": "<ISO timestamp>",
##     "repo": "owner/repo",
##     "toolchain": "vX.Y.Z",
##     "layers": [
##       {
##         "name": "drbd",
##         "title": "drbd",
##         "description": "...",
##         "image": "ghcr.io/kairos-io/hadron-layers/drbd",
##         "source": "https://github.com/kairos-io/hadron",
##         "support": "official",
##         "status": "stable",
##         "hadron_compat": "*",
##         "kernel_compat": "*",
##         "latest": "9.3.5",
##         "tags": [
##           {"tag": "9.3.5-k7.3.8", "kernel": "7.3.8", "digest": "sha256:...", "created": "...", "sysext": {}}
##         ]
##       }
##     ]
##   }
##
## hadron_compat and kernel_compat are per tag, read from the labels of the
## published image (compat-backfill.json and the toolchain release cover tags
## published before the labels), and the layer carries those of its latest tag.
## For a layer with no published tag, kernel_compat is its range in
## KERNEL_LAYERS, `*` for the others. `kernel` on a tag is the exact kernel that
## build is for, and is absent on a layer without kernel modules.
##
## Environment:
##   REPO       owner/repo the catalog belongs to (required)
##   NAMESPACE  ghcr namespace of the layer packages (default: owner of REPO)
##   GH_TOKEN   token with `read:packages` for the package versions
##   JOBS       registry lookups to run at once (default: 16)

set -euo pipefail

REPO="${REPO:?REPO is required (owner/repo)}"
OUT="${1:-releases.json}"
NAMESPACE="${NAMESPACE:-${REPO%%/*}}"

echo "Discovering layers from docker-bake.hcl..." >&2

bake=$(docker buildx bake --print 2>/dev/null)
if [[ -z "$bake" ]]; then
  echo "ERROR: docker buildx bake --print produced no output" >&2
  exit 1
fi

## The kernel range of each kernel-module layer.
kernel_ranges=$(docker buildx bake --progress=quiet --list type=variables,format=json 2>/dev/null |
  jq -r '(map(select(.name == "KERNEL_LAYERS")) | first | .value) // "{}"')

toolchain=$(jq -r 'first(.target[] | .args.HADRON_TOOLCHAIN_VERSION // empty) // ""' <<<"$bake")

## Scratch space for the parallel steps below.
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/layers" "$work/compat" "$work/kseries"

## How many registry lookups run at once.
JOBS="${JOBS:-16}"

## Kernel series ("7.3.x") of a Hadron release, read from the ARG KERNEL_VERSION
## in that release's Dockerfile. Cached per release in $work/kseries; empty when
## unknown.
kernel_series_of() {
  local ver="$1" f="$work/kseries/$1"
  if [[ ! -f "$f" ]]; then
    curl -fsSL "https://raw.githubusercontent.com/kairos-io/hadron/${ver}/Dockerfile" 2>/dev/null \
      | sed -n 's/^ARG KERNEL_VERSION=\([0-9]*\.[0-9]*\)\..*/\1.x/p' | head -1 > "$f.$$.tmp" || true
    mv "$f.$$.tmp" "$f"
  fi
  cat "$f"
}

BACKFILL="${BACKFILL:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/compat-backfill.json}"

## The compat of one published tag: hadron_compat and kernel_compat. Compat is a
## property of each published tag, not of the layer: drbd 9.3.4 was built for
## one kernel series and a later tag for another. The labels are read from the
## published image itself. A tag built before the labels existed has none, so
## its kernel series comes from compat-backfill.json, else from the Hadron
## release its toolchain base image names. If both fail the tag makes no claim
## ("*"). The result goes to a file, because this runs in parallel.
tag_compat() {
  local image="$1" tag="$2" labels base ver hc kc
  labels=$(docker buildx imagetools inspect "${image}:${tag}" --format '{{json .Image}}' 2>/dev/null \
    | jq -c 'if type == "object" then ([.[]? | .config.Labels? // empty] | first) // {} else {} end' 2>/dev/null) || labels='{}'
  [[ -n "$labels" ]] || labels='{}'
  hc=$(jq -r '.["io.kairos.hadron.layer.hadron-compat"] // ""' <<<"$labels")
  kc=$(jq -r '.["io.kairos.hadron.layer.kernel-compat"] // ""' <<<"$labels")
  if [[ -z "$kc" && -f "$BACKFILL" ]]; then
    kc=$(jq -r --arg l "${image##*/}" --arg t "$tag" '.[$l][$t] // ""' "$BACKFILL")
  fi
  if [[ -z "$kc" ]]; then
    base=$(jq -r '.["org.opencontainers.image.base.name"] // ""' <<<"$labels")
    ver="${base##*:}"
    if [[ "$ver" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
      kc=$(kernel_series_of "$ver")
    fi
  fi
  local key="${image//[\/:]/_}__${tag}"
  jq -n --arg image "$image" --arg tag "$tag" --arg hc "${hc:-*}" --arg kc "${kc:-*}" \
    '{image: $image, tag: $tag, hc: $hc, kc: $kc}' > "$work/compat/${key}.json"
}

## Everything about one layer that comes from the bake file and the package
## list, written to $work/layers/<layer>.json. The compat of each tag is added
## afterwards, once every tag of every layer has been looked up together.
layer_meta() {
  local layer="$1"
  ## One target describes the layer: the labels are the same for every kernel
  ## build of it.
  local target
  target=$(jq -r --arg l "$layer" '[.target | to_entries[] | select(.value.context == $l) | .key] | sort | first' <<<"$bake")
  field() { jq -r --arg t "$target" --arg k "$1" --arg d "${2:-}" '.target[$t].labels[$k] // "" | if . == "" then $d else . end' <<<"$bake"; }

  local title description source_url support status hadron_compat kernel_compat
  title=$(field "org.opencontainers.image.title" "$layer")
  description=$(field "org.opencontainers.image.description")
  source_url=$(field "org.opencontainers.image.source")
  ## A layer built before the labels existed is official, stable and any
  ## version: no label means no claim.
  support=$(field "io.kairos.hadron.layer.support" official)
  status=$(field "io.kairos.hadron.layer.status" stable)
  hadron_compat=$(field "io.kairos.hadron.layer.hadron-compat" "*")
  kernel_compat=$(jq -r --arg l "$layer" '.[$l] // "*"' <<<"$kernel_ranges")

  local first_tag image pkg pkg_enc
  first_tag=$(jq -r --arg t "$target" '.target[$t].tags[0] // ""' <<<"$bake")
  image="${first_tag%:*}"

  ## The GHCR package is the image path under the namespace, with the slash
  ## escaped for the API: ghcr.io/kairos-io/hadron-layers/git -> hadron-layers%2Fgit.
  pkg="${image#ghcr.io/"${NAMESPACE}"/}"
  if [[ -z "$pkg" || "$pkg" == "$image" ]]; then
    pkg=$(basename "$image")
  fi
  pkg_enc="${pkg//\//%2F}"

  ## A page of the package list is 30 versions by default. Every build leaves
  ## untagged versions behind, so ask for the largest page to make fewer calls.
  local versions_raw
  echo "  - ${layer}: querying versions for ${NAMESPACE}/${pkg}..." >&2
  if ! versions_raw=$(gh api --paginate "/orgs/${NAMESPACE}/packages/container/${pkg_enc}/versions?per_page=100" 2>/dev/null); then
    echo "    (failed to query versions for ${layer}: package private, missing, or the token cannot read packages)" >&2
    versions_raw='[]'
  fi

  ## One entry per release tag of every published version: <version>, or
  ## <version>-k<kernel> for a kernel build, and that kernel is added to the
  ## entry. Any other tag (latest, main, a pull request or a commit) is not a
  ## release and stays out of the catalog.
  local tags
  tags=$(jq '[
      .[]
      | . as $v
      | (.metadata.container.tags // [])[]
      | select(test("^[0-9]+(\\.[0-9]+)*(-k[0-9]+(\\.[0-9]+)*)?$"))
      | {tag: ., digest: $v.name, created: $v.created_at, sysext: {}}
      | . + (if (.tag | test("-k[0-9]+(\\.[0-9]+)*$")) then {kernel: (.tag | capture("-k(?<k>[0-9]+(\\.[0-9]+)*)$").k)} else {} end)
    ] | sort_by(.created) | reverse' <<<"$versions_raw")

  ## Sysext artifacts are a separate nested package, tagged <tag>-<arch>. A
  ## missing package leaves the sysext object empty.
  local sysext_pkg sysext_pkg_enc sysext_raw sysext_entries
  sysext_pkg="hadron-layers/sysext/${layer}"
  sysext_pkg_enc="${sysext_pkg//\//%2F}"
  if ! sysext_raw=$(gh api --paginate "/orgs/${NAMESPACE}/packages/container/${sysext_pkg_enc}/versions?per_page=100" 2>/dev/null); then
    echo "    (no sysext package found for ${layer})" >&2
    sysext_raw='[]'
  fi
  sysext_entries=$(jq --arg image "ghcr.io/${NAMESPACE}/${sysext_pkg}" '[
      .[]
      | . as $v
      | (.metadata.container.tags // [])[]
      | capture("^(?<version>.*)-(?<arch>amd64|arm64)$")?
      | select(. != null)
      | {version, arch, oci: ($image + "@" + $v.name)}
    ]' <<<"$sysext_raw")
  tags=$(jq --argjson artifacts "$sysext_entries" '
    map(. as $tag
      | .sysext = (reduce ($artifacts[] | select(.version == $tag.tag)) as $artifact
          ({}; .[$artifact.arch] = {oci: $artifact.oci})))
  ' <<<"$tags")

  jq -n \
    --arg name "$layer" --arg title "$title" --arg description "$description" \
    --arg image "$image" --arg source "$source_url" --arg support "$support" \
    --arg status "$status" --arg hadron_compat "$hadron_compat" \
    --arg kernel_compat "$kernel_compat" --argjson tags "$tags" \
    '{name: $name, title: $title, description: $description, image: $image,
      source: $source, support: $support, status: $status,
      hadron_compat: $hadron_compat, kernel_compat: $kernel_compat, tags: $tags}' \
    > "$work/layers/${layer}.json"
}

## The layers are independent, so the package lists are fetched side by side.
pids=()
for layer in $(jq -r '[.target[] | .context] | unique[]' <<<"$bake"); do
  layer_meta "$layer" &
  pids+=($!)
done
for pid in "${pids[@]}"; do
  wait "$pid" || { echo "ERROR: a layer could not be read" >&2; exit 1; }
done

## Then every tag of every layer is looked up in one pool, so a layer with many
## tags does not hold the others back.
export work BACKFILL
export -f kernel_series_of tag_compat
## The single quotes are for the child shell, which expands $0 and $1.
# shellcheck disable=SC2016
for f in "$work"/layers/*.json; do
  jq -r '.image as $i | .tags[] | "\($i) \(.tag)"' "$f"
done | xargs -r -P "$JOBS" -L 1 bash -c 'tag_compat "$0" "$1"'

compat='[]'
mapfile -t compat_files < <(compgen -G "$work/compat/*.json" || true)
if [[ ${#compat_files[@]} -gt 0 ]]; then
  compat=$(jq -s '.' "${compat_files[@]}")
fi

## Add the compat to every tag. "Latest" is the highest plain version tag, else
## the newest by date. The layer-level fields describe the latest tag. The bake
## labels and the KERNEL_LAYERS range are only the fallback for a layer with no
## published tag.
layers=$(jq -s --argjson compat "$compat" '
  map(
    . as $layer
    | .tags |= map(. as $t
        | ($compat | map(select(.image == $layer.image and .tag == $t.tag)) | first) as $m
        | . + {hadron_compat: ($m.hc // "*"), kernel_compat: ($m.kc // "*")})
    | (.tags
        | (map(select(.tag | test("^[0-9]+(\\.[0-9]+)*$")))
            | sort_by(.tag | split(".") | map(tonumber))
            | reverse
            | .[0].tag)
          // (.[0].tag // "")) as $latest
    | (.tags | map(select(.tag == $latest)) | first) as $lt
    | . + {latest: $latest}
      + (if $lt then {hadron_compat: $lt.hadron_compat, kernel_compat: $lt.kernel_compat} else {} end))
' "$work"/layers/*.json)

tag_count=$(jq '[.[].tags | length] | add // 0' <<<"$layers")
if [[ "$tag_count" -eq 0 ]]; then
  echo "ERROR: no published tag found for any layer. The token cannot read the packages, and an empty catalog would replace the good one." >&2
  exit 1
fi

jq -n --arg repo "$REPO" --arg toolchain "$toolchain" --argjson layers "$layers" \
  '{generated: (now | todate), repo: $repo, toolchain: $toolchain, layers: ($layers | sort_by(.name))}' > "$OUT"

echo "Wrote $(jq '.layers | length' "$OUT") layer(s) with ${tag_count} total tag(s) to ${OUT}" >&2
