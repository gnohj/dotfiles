#!/usr/bin/env bash
# Chains the private dotfiles-work overlay onto every full apply; machines without its config skip it.
set -euo pipefail

config="$HOME/.config/chezmoi-work/chezmoi.toml"
[ -f "$config" ] || exit 0

exec "${CHEZMOI_EXECUTABLE:-chezmoi}" --config "$config" apply
