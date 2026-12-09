#!/usr/bin/env bash
# Installs the root-owned infinitary-upgrade and its passwordless sudoers rule; run_after so a box that gains infinitary-bin later still gets them.
set -eu

[ "$(uname)" = "Linux" ] || exit 0
command -v pacman >/dev/null 2>&1 && pacman -Q infinitary-bin >/dev/null 2>&1 || exit 0

target=/usr/local/sbin/infinitary-upgrade
rule="$(id -un) ALL=(root) NOPASSWD: $target"

dir="$(mktemp -d)"
trap 'rm -rf "$dir"' EXIT

# Passwordless root: takes only a version, which must be the tap's stable release, and builds that release's checksummed PKGBUILD as nobody.
cat >"$dir/infinitary-upgrade" <<'EOF'
#!/bin/bash
set -euo pipefail
export PATH=/usr/bin
umask 022
if [ "$#" != 1 ] || ! [[ "$1" =~ ^[0-9]+(\.[0-9]+){1,3}$ ]]; then
  echo "usage: infinitary-upgrade VERSION" >&2
  exit 2
fi
case "$(uname -m)" in
  x86_64) sys=x64 ;;
  aarch64) sys=arm64 ;;
  *) echo "infinitary-upgrade: no Arch build for $(uname -m)" >&2; exit 2 ;;
esac
manifest="$(curl -fsSL --max-time 30 https://raw.githubusercontent.com/infinitary-labs/homebrew-tap/main/infinitary-builds.json)"
IFS=$'\t' read -r version url sha < <(jq -r --arg s "$sys" '.channels.stable | [.version, .systems.linux[$s].arch.url, .systems.linux[$s].arch.sha256] | @tsv' <<<"$manifest")
if [ "$version" != "$1" ]; then
  echo "infinitary-upgrade: the stable release is $version, not $1" >&2
  exit 1
fi
suffix=""
[ "$sys" = arm64 ] && suffix="-arm64"
if [ "$url" != "https://github.com/infinitary-labs/homebrew-tap/releases/download/infinitary-v$version/infinitary-bin-$version$suffix.PKGBUILD" ] || ! [[ "$sha" =~ ^[0-9a-f]{64}$ ]]; then
  echo "infinitary-upgrade: the manifest names no usable PKGBUILD for $version" >&2
  exit 1
fi
have="$(pacman -Q infinitary-bin | awk '{ print $2 }')"
if (( $(vercmp "${have%-*}" "$version") >= 0 )); then
  echo "infinitary-upgrade: infinitary-bin $have is not older than $version"
  exit 0
fi
dir="$(mktemp -d -p /var/tmp infinitary-upgrade.XXXXXX)"
trap 'rm -rf "$dir"' EXIT
curl -fsSL --max-time 60 -o "$dir/PKGBUILD" "$url"
echo "$sha  $dir/PKGBUILD" | sha256sum -c --quiet
chown -R nobody:nobody "$dir"
cd "$dir"
runuser -u nobody -- env -i PATH=/usr/bin HOME="$dir" LANG=C.UTF-8 makepkg --nodeps --noconfirm
chown -R root:root "$dir"
pkgs=("$dir"/infinitary-bin-"$version"-*.pkg.tar.zst)
[ -f "${pkgs[0]}" ] || { echo "infinitary-upgrade: makepkg left no infinitary-bin $version package" >&2; exit 1; }
OMARCHY_ALLOW_DIRECT_PACMAN=1 pacman -U --needed --noconfirm "${pkgs[0]}"
EOF
printf '%s\n' "$rule" >"$dir/sudoers"

if cmp -s "$dir/infinitary-upgrade" "$target" && sudo -n -l 2>/dev/null | sed 's/^[[:space:]]*//' | grep -qxF "(root) NOPASSWD: $target"; then
  exit 0
fi
if [ ! -t 0 ] && ! sudo -n true 2>/dev/null; then
  echo "!! infinitary-upgrade not installed - run chezmoi apply in a terminal on this box"
  exit 0
fi

echo "==> installing $target and its sudoers rule"
sudo install -o root -g root -m 0755 "$dir/infinitary-upgrade" "$target"
sudo visudo -cqf "$dir/sudoers"
sudo install -o root -g root -m 0440 "$dir/sudoers" /etc/sudoers.d/infinitary-upgrade
