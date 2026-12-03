#!/usr/bin/env bash

# macOS only: toggles the local Ghostty GUI and reloads it by osascript keystroke; a no-op on the headless VPS.
[[ "$OSTYPE" == darwin* ]] || exit 0

GHOSTTY_CONFIG="$HOME/.config/ghostty/config"

if grep -q "^background-opacity *=" "$GHOSTTY_CONFIG" 2>/dev/null; then
  current_opacity=$(grep "^background-opacity *=" "$GHOSTTY_CONFIG" | cut -d'=' -f2 | tr -d ' ' | head -n1)
else
  current_opacity="1.0"
fi

if grep -q "^# background-opacity *=" "$GHOSTTY_CONFIG" 2>/dev/null; then
  previous_opacity=$(grep "^# background-opacity *=" "$GHOSTTY_CONFIG" | cut -d'=' -f2 | tr -d ' ' | head -n1)
else
  previous_opacity="0.85" # default fallback
fi

# Toggle logic
if [ "$current_opacity" = "1.0" ] || [ "$current_opacity" = "1" ]; then
  # Going from opaque to transparent - use the previous value or default
  new_opacity="$previous_opacity"
  comment_opacity="1.0"
  MSG="Ghostty: Transparency ON ($new_opacity)"
  echo "$MSG"
else
  # Going from transparent to opaque
  new_opacity="1.0"
  comment_opacity="$current_opacity"
  MSG="Ghostty: Transparency OFF"
  echo "$MSG"
fi

# Remove any existing background-opacity lines (both active and commented)
if [ -f "$GHOSTTY_CONFIG" ]; then
  sed -i '' '/^background-opacity *=/d' "$GHOSTTY_CONFIG"
  sed -i '' '/^# background-opacity *=/d' "$GHOSTTY_CONFIG"
fi

# Add the new active opacity and comment the previous one
echo "background-opacity = $new_opacity" >>"$GHOSTTY_CONFIG"
echo "# background-opacity = $comment_opacity" >>"$GHOSTTY_CONFIG"

# Ghostty reloads only by keystroke, so aim it at Ghostty and hand focus back; a bare one hits the frontmost app (kitty from the quake).
if command -v osascript >/dev/null 2>&1 && ps -eo comm= | grep -qE '(^|/)ghostty$'; then
  osascript <<'APPLESCRIPT' >/dev/null 2>&1 || true
tell application "System Events" to set _prev to name of first application process whose frontmost is true
tell application "Ghostty" to activate
delay 0.2
tell application "System Events" to keystroke "," using {command down, shift down}
delay 0.1
tell application "System Events" to set frontmost of first application process whose name is _prev to true
APPLESCRIPT
fi
