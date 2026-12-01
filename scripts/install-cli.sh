#!/usr/bin/env bash
set -euo pipefail

release=${1:?Pass the pinned Platform release tag}
case $release in main-[0-9]*-[0-9]*) ;; *) echo 'Invalid CLI release tag' >&2; exit 1;; esac
base="https://github.com/ringfour/ringfour-platform/releases/download/$release"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
command -v curl >/dev/null || { echo 'Install curl before installing the CLI.' >&2; exit 1; }
curl -fsSL "$base/SHA256SUMS" -o "$tmp/SHA256SUMS"
wheel=$(awk '$2 ~ /^ringfour_cli-[A-Za-z0-9._+-]+-py3-none-any\.whl$/ {print $2; count++} END {exit count != 1}' "$tmp/SHA256SUMS")
[[ -n $wheel ]] || { echo 'Release has no unique CLI wheel.' >&2; exit 1; }
curl -fsSL "$base/$wheel" -o "$tmp/$wheel"
awk -v wanted="$wheel" '$2 == wanted {print; count++} END {exit count != 1}' "$tmp/SHA256SUMS" > "$tmp/wheel.sha256"
if command -v sha256sum >/dev/null 2>&1; then
    (cd "$tmp" && sha256sum -c wheel.sha256)
else
    (cd "$tmp" && shasum -a 256 -c wheel.sha256)
fi

uv_bin=$(command -v uv || true)
if [[ -z $uv_bin ]]; then
    uv_bin=$HOME/.local/bin/uv
    if [[ ! -x $uv_bin ]]; then
        echo 'Installing uv 0.12.1 and Python 3.13 for the optional CLI…'
        curl -fsSL https://astral.sh/uv/0.12.1/install.sh -o "$tmp/install-uv.sh"
        UV_INSTALL_DIR="$HOME/.local/bin" UV_NO_MODIFY_PATH=1 sh "$tmp/install-uv.sh"
    fi
fi
version=${wheel#ringfour_cli-}
version=${version%-py3-none-any.whl}
if "$uv_bin" tool list | grep -Fxq "ringfour-cli v$version"; then
    echo "Ringfour CLI $version is already installed."
    exit 0
fi
"$uv_bin" tool install --force --python 3.13 "$tmp/$wheel"
echo "Ringfour CLI $version installed. Run ringfour-cli login to authenticate, or use Studio without CLI login."
