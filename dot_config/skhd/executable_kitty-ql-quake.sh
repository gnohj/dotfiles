#!/bin/bash
# ql quake (skhd cmd+rctrl+r, the only kitty quake): the launcher run locally in a login shell for PATH/env; foreground, since --detach silently dies here before init.
export PATH="/run/current-system/sw/bin:/opt/homebrew/bin:/usr/bin:/bin:$PATH"

# The quake covers the top edge, so sketchybar hides for as long as it is on screen.
"$HOME/.config/skhd/quick-terminal-bar.sh" kitty-quick-access &

# stty -echo via a fast /bin/sh first: zsh's ~1.5s init echoes typed keys until fzf takes the tty, so a j/k paints itself instead of scrolling.
exec /Applications/kitty.app/Contents/MacOS/kitten quick-access-terminal \
  --instance-group ql \
  --config "$HOME/.config/kitty/quick-access-terminal-ql.conf" \
  /bin/sh -c "stty -echo 2>/dev/null; /bin/zsh -l -i -c '$HOME/.config/launcher/launcher-quake.sh'; stty echo 2>/dev/null"
