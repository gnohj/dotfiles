#!/usr/bin/env bash
# Disables fm-rex-labels before chezmoi removes its units (Linux; macOS drops its launchd agent in nix-darwin).
set -u

[ "$(uname)" = "Linux" ] || exit 0
command -v systemctl >/dev/null 2>&1 || exit 0

systemctl --user disable --now fm-rex-labels.timer 2>/dev/null || true
systemctl --user stop fm-rex-labels.service 2>/dev/null || true
echo "fm-rex-labels.timer retired."
