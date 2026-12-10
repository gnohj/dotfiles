#!/usr/bin/env bash
# Settles review leases once and disables review-settle before chezmoi removes its script (Linux; macOS drops its launchd agent in nix-darwin).
set -u

[ "$(uname)" = "Linux" ] || exit 0
command -v systemctl >/dev/null 2>&1 || exit 0

settle="$HOME/.config/gh-dash/review-worktree.sh"
if [ -f "$settle" ]; then
  timeout 300 bash "$settle" settle || echo "retire-review-settle: settle did not finish; leases stay held until reclaimed by hand" >&2
fi
systemctl --user disable --now review-settle.timer 2>/dev/null || true
systemctl --user stop review-settle.service 2>/dev/null || true
echo "review-settle.timer retired."
