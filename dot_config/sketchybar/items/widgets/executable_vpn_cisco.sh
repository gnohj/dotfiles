#!/bin/bash

export PATH="/run/current-system/sw/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:$PATH"

source "$HOME/.config/sketchybar/config/colors.sh"

NAME="${NAME:-widgets.vpn}"

ICON_ON="󰒘"
ICON_OFF="󰦞"

VPN_CLI="/opt/cisco/secureclient/bin/vpn"

if [ ! -x "$VPN_CLI" ]; then
  sketchybar --set "$NAME" icon="$ICON_OFF" icon.color="$GREY" label="n/a" label.color="$GREY" label.drawing=on
  exit 0
fi

stats="$("$VPN_CLI" -s stats 2>/dev/null)"
state="$(printf '%s\n' "$stats" | sed -n 's/^ *Connection State: *//p' | head -1)"
remaining="$(printf '%s\n' "$stats" | sed -n 's/^ *Session Disconnect: *//p' | head -1)"

label="$(printf '%s\n' "$remaining" | awk '{
  d = h = m = 0; seen = 0
  for (i = 1; i < NF; i++) {
    if ($(i+1) ~ /^Days?$/) { d = $i; seen = 1 }
    if ($(i+1) ~ /^Hours?$/) { h = $i; seen = 1 }
    if ($(i+1) ~ /^Minutes?$/) { m = $i; seen = 1 }
  }
  h += d * 24
  if (!seen) exit
  if (h > 0) printf "%dh%02d", h, m
  else printf "%dm", m
}')"

case "$state" in
  Connected)
    if [ -n "$label" ]; then
      sketchybar --set "$NAME" icon="$ICON_ON" icon.color="$ACCENT" icon.padding_right=2 \
        label="$label" label.color="$TEXT" label.drawing=on
    else
      sketchybar --set "$NAME" icon="$ICON_ON" icon.color="$ACCENT" icon.padding_right=0 label.drawing=off
    fi ;;
  Connecting | Reconnecting | Disconnecting)
    sketchybar --set "$NAME" icon="$ICON_OFF" icon.color="$ACCENT" icon.padding_right=2 \
      label="…" label.color="$TEXT" label.drawing=on ;;
  *)
    sketchybar --set "$NAME" icon="$ICON_OFF" icon.color="$ACCENT" icon.padding_right=0 label.drawing=off ;;
esac
