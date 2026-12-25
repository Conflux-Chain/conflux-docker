#!/usr/bin/env bash
# Check a pushed image: it has exactly the expected platforms, and every
# manifest uses OCI layer types only. skopeo and buildah reject an image that
# mixes Docker and OCI layer types, while docker pull accepts it.
#
# Usage: scripts/verify-image.sh <image:tag> <platforms, e.g. linux/amd64,linux/arm64>
# Needs: docker buildx, jq
set -euo pipefail

REF="${1:?image reference required}"
WANT="$(tr ',' '\n' <<< "${2:?platforms required}" | sort | paste -sd, -)"
OCI_LAYER="application/vnd.oci.image.layer.v1.tar+gzip"

fail() { echo "::error::$REF: $*" >&2; exit 1; }
raw() { docker buildx imagetools inspect --raw "$1"; }

# repository without the tag or digest (the registry host may contain a ':')
REPO="${REF%@*}"
[[ "${REPO##*/}" == *:* ]] && REPO="${REPO%:*}"

check_layers() {
  local types
  types="$(jq -r '[.layers[].mediaType] | unique | join(" ")' <<< "$2")"
  [[ "$types" == "$OCI_LAYER" ]] || fail "$1: unexpected layer types: $types"
  echo "  $1: $(jq '.layers | length' <<< "$2") layers, all $OCI_LAYER"
}

echo "$REF"
top="$(raw "$REF")"
if jq -e 'has("manifests")' <<< "$top" >/dev/null; then
  got="$(jq -r '.manifests[].platform | "\(.os)/\(.architecture)"' <<< "$top" | sort | paste -sd, -)"
  while IFS=$'\t' read -r platform digest; do
    manifest="$(raw "$REPO@$digest")"
    check_layers "$platform" "$manifest"
  done < <(jq -r '.manifests[] | ["\(.platform.os)/\(.platform.architecture)", .digest] | @tsv' <<< "$top")
else
  # A single-platform image is a plain manifest; its platform is in the config.
  got="$(docker buildx imagetools inspect "$REF" --format '{{.Image.OS}}/{{.Image.Architecture}}')"
  check_layers "$got" "$top"
fi
[[ "$got" == "$WANT" ]] || fail "platforms are $got, expected $WANT"
