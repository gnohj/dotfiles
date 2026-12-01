#!/bin/bash
export PATH="$HOME/.local/bin:/run/current-system/sw/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:$PATH"

source "$HOME/.config/sketchybar/config/colors.sh"

NAME="${NAME:-widgets.dirty_repos_notification}"

LOG_DIR="$HOME/.logs/sketchybar"
mkdir -p "$LOG_DIR"
LOG_FILE="$LOG_DIR/dirty_repos_$(date '+%Y%m').log"

log_message() {
  printf '[%s] [%s] [DIRTY_REPOS] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$1" "$2" >>"$LOG_FILE"
}

DIRTY=()
while IFS=$'\t' read -r flag path; do
  [ "$flag" = true ] && DIRTY+=("${path/#$HOME/\~}")
done < <(dirty-repos)
COUNT=${#DIRTY[@]}

if [ "$COUNT" -eq 0 ]; then
  LABEL="􀆅"
  COLOR=$TEXT
elif [ "$COUNT" -le 3 ]; then
  LABEL="$COUNT"
  COLOR=$TEXT
elif [ "$COUNT" -le 6 ]; then
  LABEL="$COUNT"
  COLOR=$ORANGE
else
  LABEL="$COUNT"
  COLOR=$RED
fi

sketchybar --set "$NAME" label="$LABEL" label.color="$COLOR" icon.color="$ACCENT"

if [ "$COUNT" -gt 0 ]; then
  log_message INFO "Dirty repos ($COUNT): ${DIRTY[*]}"
else
  log_message INFO "All repos clean"
fi
