#!/bin/bash
export PATH="/run/current-system/sw/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:$PATH"

source "$HOME/.config/sketchybar/config/colors.sh"

NAME="${NAME:-widgets.tailscale}"

# nf-fa-connectdevelop mesh glyph as raw UTF-8 bytes — macOS bash 3.2 has no $'\u'.
ICON=$'\xef\x88\x8e'

TS=/Applications/Tailscale.app/Contents/MacOS/Tailscale
[ -x "$TS" ] || TS="$(command -v tailscale)"

if [ ! -x "$TS" ]; then
  sketchybar --set "$NAME" drawing=off
  exit 0
fi

# The app binary itself, not the /usr/local/bin shim, so timeout kills the process that hangs.
json="$(timeout 5 "$TS" status --json 2>/dev/null)"
state="$(printf '%s' "$json" | jq -r '.BackendState // "NoState"' 2>/dev/null)"
exit_node="$(printf '%s' "$json" | jq -r 'first(.Peer[]? | select(.ExitNode==true) | .HostName) // ""' 2>/dev/null)"

# A Rex server started with a shell's XDG env runs its own tsnet node logged out, while the system daemon stays Running.
REX="$("$HOME/.local/bin/rex-app" --cli 2>/dev/null)"
if [ "$state" = Running ] && [ -x "$REX" ] &&
  "$REX" --autostart=false --timeout 3s server status 2>/dev/null | grep -q '^tailscale: needs login'; then
  state=RexNeedsLogin
fi

case "$state" in
  Running)
    if [ -n "$exit_node" ]; then
      sketchybar --set "$NAME" drawing=on icon="$ICON" icon.color="$ACCENT" \
        label="$exit_node" label.color="$TEXT" label.drawing=on
    else
      sketchybar --set "$NAME" drawing=on icon="$ICON" icon.color="$ACCENT" label.drawing=off
    fi
    ;;
  RexNeedsLogin)
    sketchybar --set "$NAME" drawing=on icon="$ICON" icon.color="$RED" \
      label="rex" label.color="$RED" label.drawing=on ;;
  Starting | Stopping)
    sketchybar --set "$NAME" drawing=on icon="$ICON" icon.color="$YELLOW" \
      label="…" label.color="$YELLOW" label.drawing=on ;;
  *)
    sketchybar --set "$NAME" drawing=on icon="$ICON" icon.color="$RED" label.drawing=off ;;
esac
