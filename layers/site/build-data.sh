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

layers='[]'
## Kernel series ("7.3.x") of a Hadron release, read from the ARG KERNEL_VERSION
## in that release's Dockerfile. Cached per release; empty when unknown.
declare -A KSERIES_CACHE=()
kernel_series_of() {
  local ver="$1"
  if [[ -z "${KSERIES_CACHE[$ver]+x}" ]]; then
    KSERIES_CACHE[$ver]=$(curl -fsSL "https://raw.githubusercontent.com/kairos-io/hadron/${ver}/Dockerfile" 2>/dev/null \
      | sed -n 's/^ARG KERNEL_VERSION=\([0-9]*\.[0-9]*\)\..*/\1.x/p' | head -1 || true)
  fi
  printf '%s' "${KSERIES_CACHE[$ver]}"
}

BACKFILL="${BACKFILL:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/compat-backfill.json}"

## Add hadron_compat and kernel_compat to every tag of an image. Compat is a
## property of each published tag, not of the layer: drbd 9.3.4 was built for
## one kernel series and a later tag for another. The labels are read from the
## published image itself. A tag built before the labels existed has none, so
## its kernel series comes from compat-backfill.json, else from the Hadron
## release its toolchain base image names. If both fail, or the layer has no
## kernel module, the tag makes no claim ("*").
compat_per_tag() {
  local image="$1" tags="$2" tag labels base ver hc kc kernel_layer out='[]'
  while IFS= read -r tag; do
    labels=$(docker buildx imagetools inspect "${image}:${tag}" --format '{{json .Image}}' 2>/dev/null \
      | jq -c 'if type == "object" then ([.[]? | .config.Labels? // empty] | first) // {} else {} end' 2>/dev/null) || labels='{}'
    [[ -n "$labels" ]] || labels='{}'
    hc=$(jq -r '.["io.kairos.hadron.layer.hadron-compat"] // ""' <<<"$labels")
    kc=$(jq -r '.["io.kairos.hadron.layer.kernel-compat"] // ""' <<<"$labels")
    ## Only a kernel-module layer (KERNEL_LAYERS) depends on a kernel. For any
    ## other layer no label means no claim, not the kernel of the Hadron release
    ## it was built next to.
    kernel_layer=false
    jq -e --arg l "${image##*/}" 'has($l)' <<<"$kernel_ranges" >/dev/null && kernel_layer=true
    if [[ -z "$kc" && "$kernel_layer" == true && -f "$BACKFILL" ]]; then
      kc=$(jq -r --arg l "${image##*/}" --arg t "$tag" '.[$l][$t] // ""' "$BACKFILL")
    fi
    if [[ -z "$kc" && "$kernel_layer" == true ]]; then
      base=$(jq -r '.["org.opencontainers.image.base.name"] // ""' <<<"$labels")
      ver="${base##*:}"
      [[ "$ver" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] && kc=$(kernel_series_of "$ver")
    fi
    out=$(jq --arg tag "$tag" --arg hc "${hc:-*}" --arg kc "${kc:-*}" \
      '. += [{key: $tag, hc: $hc, kc: $kc}]' <<<"$out")
  done < <(jq -r '.[].tag' <<<"$tags")
  jq --argjson c "$out" '
    map(. as $t | ($c | map(select(.key == $t.tag)) | first) as $m
      | . + {hadron_compat: ($m.hc // "*"), kernel_compat: ($m.kc // "*")})' <<<"$tags"
}

for layer in $(jq -r '[.target[] | .context] | unique[]' <<<"$bake"); do
  ## One target describes the layer: the labels are the same for every kernel
  ## build of it.
  target=$(jq -r --arg l "$layer" '[.target | to_entries[] | select(.value.context == $l) | .key] | sort | first' <<<"$bake")
  field() { jq -r --arg t "$target" --arg k "$1" --arg d "${2:-}" '.target[$t].labels[$k] // "" | if . == "" then $d else . end' <<<"$bake"; }

  title=$(field "org.opencontainers.image.title" "$layer")
  description=$(field "org.opencontainers.image.description")
  source_url=$(field "org.opencontainers.image.source")
  ## A layer built before the labels existed is official, stable and any
  ## version: no label means no claim.
  support=$(field "io.kairos.hadron.layer.support" official)
  status=$(field "io.kairos.hadron.layer.status" stable)
  hadron_compat=$(field "io.kairos.hadron.layer.hadron-compat" "*")
  kernel_compat=$(jq -r --arg l "$layer" '.[$l] // "*"' <<<"$kernel_ranges")

  first_tag=$(jq -r --arg t "$target" '.target[$t].tags[0] // ""' <<<"$bake")
  image="${first_tag%:*}"

  ## The GHCR package is the image path under the namespace, with the slash
  ## escaped for the API: ghcr.io/kairos-io/hadron-layers/git -> hadron-layers%2Fgit.
  pkg="${image#ghcr.io/"${NAMESPACE}"/}"
  if [[ -z "$pkg" || "$pkg" == "$image" ]]; then
    pkg=$(basename "$image")
  fi
  pkg_enc="${pkg//\//%2F}"

  echo "  - ${layer}: querying versions for ${NAMESPACE}/${pkg}..." >&2
  if ! versions_raw=$(gh api --paginate "/orgs/${NAMESPACE}/packages/container/${pkg_enc}/versions" 2>/dev/null); then
    echo "    (failed to query versions: package private, missing, or the token cannot read packages)" >&2
    versions_raw='[]'
  fi

  ## One entry per release tag of every published version: <version>, or
  ## <version>-k<kernel> for a kernel build, and that kernel is added to the
  ## entry. Any other tag (latest, main, a pull request or a commit) is not a
  ## release and stays out of the catalog.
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
  sysext_pkg="hadron-layers/sysext/${layer}"
  sysext_pkg_enc="${sysext_pkg//\//%2F}"
  if ! sysext_raw=$(gh api --paginate "/orgs/${NAMESPACE}/packages/container/${sysext_pkg_enc}/versions" 2>/dev/null); then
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

  tags=$(compat_per_tag "$image" "$tags")

  ## "Latest" is the highest plain version tag, else the newest by date.
  latest=$(jq -r '
      (map(select(.tag | test("^[0-9]+(\\.[0-9]+)*$")))
        | sort_by(.tag | split(".") | map(tonumber))
        | reverse
        | .[0].tag)
      // (.[0].tag // "")
    ' <<<"$tags")

  ## The layer-level fields describe the latest tag. The bake labels and the
  ## KERNEL_LAYERS range are only the fallback for a layer with no published tag.
  latest_compat=$(jq -c --arg l "$latest" 'map(select(.tag == $l)) | first // empty | [.hadron_compat, .kernel_compat]' <<<"$tags")
  if [[ -n "$latest_compat" ]]; then
    hadron_compat=$(jq -r '.[0]' <<<"$latest_compat")
    kernel_compat=$(jq -r '.[1]' <<<"$latest_compat")
  fi

  layers=$(jq \
    --arg name "$layer" --arg title "$title" --arg description "$description" \
    --arg image "$image" --arg source "$source_url" --arg support "$support" \
    --arg status "$status" --arg hadron_compat "$hadron_compat" \
    --arg kernel_compat "$kernel_compat" --arg latest "$latest" \
    --argjson tags "$tags" \
    '. += [{name: $name, title: $title, description: $description, image: $image,
            source: $source, support: $support, status: $status,
            hadron_compat: $hadron_compat, kernel_compat: $kernel_compat,
            latest: $latest, tags: $tags}]' <<<"$layers")
done

tag_count=$(jq '[.[].tags | length] | add // 0' <<<"$layers")
if [[ "$tag_count" -eq 0 ]]; then
  echo "ERROR: no published tag found for any layer. The token cannot read the packages, and an empty catalog would replace the good one." >&2
  exit 1
fi

jq -n --arg repo "$REPO" --arg toolchain "$toolchain" --argjson layers "$layers" \
  '{generated: (now | todate), repo: $repo, toolchain: $toolchain, layers: ($layers | sort_by(.name))}' > "$OUT"

echo "Wrote $(jq '.layers | length' "$OUT") layer(s) with ${tag_count} total tag(s) to ${OUT}" >&2
