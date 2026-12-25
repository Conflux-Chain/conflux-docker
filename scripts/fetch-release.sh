#!/usr/bin/env bash
# Download the Linux binaries of a conflux-rust GitHub release and lay them out
# as the build context expected by Dockerfile.release:
#
#   dist/<amd64|arm64>/conflux     binary
#   dist/<amd64|arm64>/run/        config files shipped with the release
#
# Images are only ever built from the binaries attached to the release, never
# from source, because the two are not guaranteed to match.
#
# Usage: scripts/fetch-release.sh <release tag, e.g. v3.2.0>
# Needs: gh (logged in, or GH_TOKEN set), tar
set -euo pipefail

VERSION="${1:-}"
REPO="${RELEASE_REPO:-Conflux-Chain/conflux-rust}"
IMAGE="${IMAGE:-confluxchain/conflux-rust}"

fail() { echo "::error::$*" >&2; exit 1; }
sha256() { if command -v sha256sum >/dev/null; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -d' ' -f1; }

[[ "$VERSION" =~ ^v[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z]+)*$ ]] || fail "invalid release tag: '$VERSION' (expected e.g. v3.2.0 or v3.2.0-testnet)"

cd "$(dirname "$0")/.."
rm -rf dist
mkdir -p dist
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# name <TAB> sha256 of every asset
gh api "repos/$REPO/releases/tags/$VERSION" \
  --jq '.assets[] | [.name, (.digest // "" | ltrimstr("sha256:"))] | @tsv' > "$TMP/assets.tsv" \
  || fail "release $VERSION not found in $REPO"

for pair in amd64:x86_64 arm64:aarch64; do
  arch="${pair%%:*}"
  name="conflux-$VERSION-linux-${pair##*:}-glibc2.27.tar.gz"
  cut -f1 "$TMP/assets.tsv" | grep -Fxq -- "$name" \
    || fail "release $VERSION has no $name; upload it to the release, then run this again"

  gh release download "$VERSION" --repo "$REPO" --pattern "$name" --dir "$TMP"
  want="$(awk -F'\t' -v n="$name" '$1 == n { print $2 }' "$TMP/assets.tsv")"
  got="$(sha256 "$TMP/$name")"
  if [[ -n "$want" && "$want" != "$got" ]]; then
    fail "$name: sha256 mismatch (expected $want, got $got)"
  fi

  mkdir -p "dist/$arch/run"
  tar -xzf "$TMP/$name" -C "dist/$arch/run"
  [[ -f "dist/$arch/run/conflux" ]] || fail "$name does not contain a 'conflux' binary at its top level"
  mv "dist/$arch/run/conflux" "dist/$arch/conflux"
  chmod +x "dist/$arch/conflux"

  # The config file decides the network. prepare-config.sh knows only these two.
  if [[ -f "dist/$arch/run/hydra.toml" ]]; then
    network=mainnet
  elif [[ -f "dist/$arch/run/testnet.toml" ]]; then
    network=testnet
  else
    fail "$name has neither hydra.toml nor testnet.toml; only mainnet and testnet releases are supported"
  fi
  case "$VERSION" in *-testnet*) named=testnet ;; *) named=mainnet ;; esac
  [[ $network == "$named" ]] || fail "$name ships the $network config, but $VERSION is a $named release"
done

tags="$IMAGE:${VERSION#v}"
if [[ $network == mainnet ]]; then
  tags="$tags,$IMAGE:${VERSION#v}-mainnet"
fi
echo "tags=$tags" | tee -a "${GITHUB_OUTPUT:-/dev/null}"

echo "binaries:"
for f in dist/*/conflux; do echo "  $(sha256 "$f")  $f"; done
