#!/usr/bin/env bash
# install-deps.sh <worktree-path>: background pnpm install + completion notify for one pool worktree; best-effort, always exits 0.

set -uo pipefail
export PATH="$HOME/.local/bin:$HOME/.local/share/mise/shims:/run/current-system/sw/bin:/opt/homebrew/bin:$PATH"
# Align PNPM_HOME (store path) with interactive zsh so the next `pn i` doesn't
# detect a layout mismatch and nuke the node_modules we just installed.
[ -f "$HOME/.zsh_gnohj_env" ] && . "$HOME/.zsh_gnohj_env" 2>/dev/null

WT="${1:-}"
[ -n "$WT" ] && [ -d "$WT" ] || exit 0
[ -f "$WT/pnpm-lock.yaml" ] || exit 0
command -v pnpm >/dev/null 2>&1 || exit 0

MUX="$("$HOME/.local/bin/mux/mux" kind 2>/dev/null || echo none)"

label="${WT#"$HOME"/.treehouse/}" # e.g. review-130256/2/review

# DETACHED so the caller returns immediately. Reuse keeps node_modules across
# leases, so --frozen-lockfile is near-instant when the lockfile is unchanged; a
# fresh/reset slot pays a full install here in the background.
( (
  cd "$WT" || exit
  start=$(date +%s)
  if pnpm install --frozen-lockfile >/dev/null 2>&1; then
    msg="✅ treehouse: $label deps ready ($(($(date +%s) - start))s)"
  else
    msg="⚠️ treehouse: $label pnpm install failed"
  fi
  case "$MUX" in
    rex)
      "$HOME/.local/bin/mux/mux" notify --title "treehouse deps" "$msg" 2>/dev/null || true
      ;;
    *)
      # no multiplexer context — desktop notif only.
      command -v mac-notify >/dev/null 2>&1 && mac-notify -t "treehouse deps" -m "$msg" -T 5 2>/dev/null
      ;;
  esac
) </dev/null >/dev/null 2>&1 & ) 2>/dev/null
echo "pnpm install started (background): $label"
exit 0
