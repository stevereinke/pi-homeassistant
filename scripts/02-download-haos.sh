#!/usr/bin/env bash
# Downloads the Home Assistant OS image for the Raspberry Pi 4 and verifies
# its SHA-256 checksum against the one published on GitHub.
#
# Usage: scripts/02-download-haos.sh [VERSION]   (default: latest release)

source "$(dirname "$0")/lib.sh"

repo="home-assistant/operating-system"
board="rpi4-64"
images_dir="$(dirname "$0")/../images"

if [[ $# -ge 1 ]]; then
  release_url="https://api.github.com/repos/$repo/releases/tags/$1"
else
  release_url="https://api.github.com/repos/$repo/releases/latest"
fi

release="$(curl -fsSL "$release_url")"
version="$(jq -r .tag_name <<<"$release")"
name="haos_${board}-${version}.img.xz"
asset="$(jq -c --arg n "$name" '.assets[] | select(.name == $n)' <<<"$release")"
[[ -n "$asset" ]] || die "$name not found in release $version"

mkdir -p "$images_dir"
target="$images_dir/$name"

if [[ ! -f "$target" ]]; then
  echo "Downloading $name ..."
  curl -fL --progress-bar -o "$target" "$(jq -r .browser_download_url <<<"$asset")"
fi

expected="$(jq -r .digest <<<"$asset" | sed 's/^sha256://')"
actual="$(sha256sum "$target" | cut -d' ' -f1)"
[[ "$expected" == "$actual" ]] || die "Checksum mismatch (expected $expected, got $actual)"
xz -t "$target"

echo "Image OK: $target"
