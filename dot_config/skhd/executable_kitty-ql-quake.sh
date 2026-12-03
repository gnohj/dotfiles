#!/bin/bash
# ql quake: runs the launcher LOCALLY in a kitty quick-access window (skhd
# cmd+rctrl+r, the only kitty quake), via interactive login shell (zsh -l -i -c)
# so it inherits PATH/env.
# Foreground, NOT --detach: --detach silently dies on this machine before init.
export PATH="/run/current-system/sw/bin:/opt/homebrew/bin:/usr/bin:/bin:$PATH"

# A notch display already starts panels below sketchybar; anything else needs the bar's height as a margin.
margin_top=0
notch=$(osascript -l JavaScript -e 'ObjC.import("AppKit"); $.NSScreen.mainScreen.safeAreaInsets.top' 2>/dev/null)
if [[ "${notch:-0}" == 0 ]]; then
  margin_top=$(sketchybar --query bar 2>/dev/null | jq -r 'if .drawing == "on" then .height + 2 * .y_offset else 0 end' 2>/dev/null)
fi

# stty -echo via a fast /bin/sh first: until fzf takes the tty, zsh's ~1.5s init echoes
# anything typed, so a j/k aimed at the menu paints itself instead of scrolling.
exec /Applications/kitty.app/Contents/MacOS/kitten quick-access-terminal \
  --instance-group ql \
  --config "$HOME/.config/kitty/quick-access-terminal-ql.conf" \
  -o "margin_top=${margin_top:-0}" \
  /bin/sh -c "stty -echo 2>/dev/null; /bin/zsh -l -i -c '$HOME/.config/launcher/launcher-quake.sh'; stty echo 2>/dev/null"
