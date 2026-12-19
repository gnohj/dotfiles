#!/usr/bin/env bash
# shellcheck disable=SC1090,SC2154

# Usage: colorscheme-selector.sh [name-filter] [header] [prompt] | <wallpaper image>. Enter keeps, Esc reverts, Tab toggles live preview.

list="$HOME/.config/colorscheme/list"
active="$HOME/.config/colorscheme/active/active-colorscheme.sh"
setter="${COLORSCHEME_SET_SCRIPT:-$HOME/.config/zshrc/colorscheme-set.sh}"
state="${XDG_STATE_HOME:-$HOME/.local/state}/colorscheme"
lock="$state/lock"
gen="${THEME_GENERATOR:-$HOME/.local/bin/theme-from-wallpaper}"
vid="$HOME/.local/bin/theme-vid"
new_row="+ search wallpapers"
# ANSI indexes, not palette hexes, so the picker's own chrome follows the terminal as it repaints.
fzf_colors="bg+:8,fg+:7,hl+:4,fg:2,info:8,prompt:4,pointer:4,marker:4,header:8,border:6"

current() {
  local to
  to=$(readlink "$active" 2>/dev/null) && [ -f "$list/${to##*/}" ] && printf '%s' "${to##*/}"
}

pending() { want=$(cat "$state/want" 2>/dev/null) && [ -f "$list/$want" ] && [ "$want" != "$(current)" ]; }

# One worker at a time, always applying the newest request, so fast scrolling never lands an older theme last.
worker() {
  while pending && mkdir "$lock" 2>/dev/null; do
    while pending; do "$setter" --preview "$want" >/dev/null 2>&1 || rm -f "$state/want"; done
    rmdir "$lock"
  done
}

# Stop previewing and let an in-flight apply finish (5s cap, so a hung setter cannot hang the picker).
settle() {
  rm -f "$state/want"
  for _ in {1..100}; do
    [ -d "$lock" ] || break
    sleep 0.05
  done
}

revert() {
  settle
  local origin
  origin=$(cat "$state/origin" 2>/dev/null)
  [ -z "$origin" ] || [ "$origin" = "$(current)" ] || "$setter" --preview "$origin" >/dev/null 2>&1
}

# Kitty unicode placeholders are plain text cells, so fzf lays the image out like any line; returns 1 where the terminal cannot draw them.
thumbable() {
  case "${TERM_PROGRAM:-}${KITTY_WINDOW_ID:+kitty}" in rex | ghostty | *kitty) command -v kitten >/dev/null 2>&1 ;; *) return 1 ;; esac
}

thumb() {
  thumbable && [ "$3" -ge 3 ] && [ -f "$1" ] || return 1
  # The last icat line is a bare reset with no newline, which makes fzf draw a scroll marker; fold it into the line before.
  kitten icat --clear --transfer-mode=stream --unicode-placeholder --stdin=no --align=left --place="${2}x${3}@0x0" "$1" 2>/dev/null | sed '$d' | sed $'$s/$/\e[m/'
}

image_preview() {
  local cols="${FZF_PREVIEW_COLUMNS:-40}" lines="${FZF_PREVIEW_LINES:-0}" caption
  # Folded here, not by fzf, so the image height stays exact.
  if [ -f "$1.caption" ]; then
    caption=$(fold -s -w "$((cols > 2 ? cols - 1 : 1))" "$1.caption")
    printf '\e[33m%s\e[m\n\n' "$caption"
    lines=$((lines - $(wc -l <<<"$caption") - 1))
  fi
  thumb "$1" "$cols" "$lines" || printf '%s\n' "$1"
}

# A video theme whose clip was never fetched or built shows only its still until it is picked once.
unfetched() {
  local wp stem c
  grep -q '^wallpaper_intro_source=' "$1" || return 1
  wp=$(sed -n 's/^wallpaper="\(.*\)"$/\1/p' "$1")
  wp=${wp/\$HOME/$HOME}
  stem=${wp##*/}
  stem=${stem%.*}
  for c in "${wp%/*}/loops/$stem".{mp4,m4v,mov} "${wp%/*}/loops/$stem".*.mp4; do
    [ -f "$c" ] && return 1
  done
  return 0
}

top_rows() {
  local cur n f mark flag stars new="" first="" starred="" rest=""
  cur=$(cat "$state/origin" 2>/dev/null)
  stars=$'\n'$("$gen" --starred-themes 2>/dev/null)$'\n'
  printf '%s\t%s\n' "$new_row" "$new_row"
  "$gen" --favorites --keep 2>/dev/null
  shopt -s nullglob nocasematch
  [ -f "$list/${THEME_NEW:-}" ] && new="$THEME_NEW"$'\t'"    $THEME_NEW"$'\n'
  while IFS= read -r n; do
    f="$list/$n"
    [ -e "$f" ] && [ "$n" != "${THEME_NEW:-}" ] || continue
    case "$n" in *"${COLORSCHEME_FILTER:-}"*) ;; *) continue ;; esac
    mark="  "
    case "$stars" in *$'\n'"$n"$'\n'*) mark=$'\e[33m★\e[m ' ;; esac
    flag="  "
    if [ "$n" = "$cur" ]; then
      flag=$'\e[34m●\e[m '
    elif [ -x "$vid" ] && unfetched "$f"; then
      flag=$'\e[2m⇣\e[m '
    fi
    if [ "$n" = "$cur" ]; then
      first="$n"$'\t'"$mark$flag$n"$'\n'
    elif [ "$mark" != "  " ]; then
      starred+="$n"$'\t'"$mark$flag$n"$'\n'
    else
      rest+="$n"$'\t'"$mark$flag$n"$'\n'
    fi
  done < <("$gen" --themes 2>/dev/null)
  printf '%s' "$new$first$starred$rest"
}

fetch() {
  local args=(--online)
  [ -e "$state/match" ] && args+=(--match) && "$gen" --tint >"$state/tint"
  "$gen" "${args[@]}" >/dev/null 2>"$state/online-error"
}

wall_header() {
  printf 'New theme from a wallpaper\nspace stars one to keep, r fetches a new batch, ▶ are video themes you do not have\nc matches the active theme'"'"'s colors: '
  if [ -e "$state/match" ]; then printf 'on  %s\n' "$(cat "$state/tint" 2>/dev/null)"; else printf 'off\n'; fi
  head -n 1 "$state/online-error" 2>/dev/null
}

preview() {
  case "$1" in /*)
    image_preview "$1"
    return 0
    ;;
  esac
  [ -f "$list/$1" ] || return 0
  . "$list/$1"
  # A video theme's still and intro download on first use; resting on the row starts both, as Omarchy prepares an intro on hover.
  if [ -n "${wallpaper_source:-}" ] && [ -x "$vid" ]; then
    printf '%s' "$1" >"$state/hover"
    (
      set -m
      "$vid" prefetch "$list/$1" "$state/hover" &
    ) >/dev/null 2>&1
    for _ in {1..80}; do
      [ -f "$wallpaper" ] && break
      sleep 0.05
    done
  fi
  local live=OFF cols="${FZF_PREVIEW_COLUMNS:-60}" lines="${FZF_PREVIEW_LINES:-0}" used=7 c
  # With no named theme to return to, Esc could not undo a preview, so nothing is previewed.
  if [ ! -e "$state/live-off" ] && [ -s "$state/origin" ]; then
    live=ON
    printf '%s' "$1" >"$state/want"
    # Own process group: fzf kills the preview's group on every cursor move, and a half-finished apply must not die with it.
    (
      set -m
      "$0" --worker &
    ) >/dev/null 2>&1
  fi

  local B C P T U H K F S Y N M R
  rgb() { printf -v "$1" '\e[%d;2;%d;%d;%dm' "$2" "0x${3:1:2}" "0x${3:3:2}" "0x${3:5:2}"; }
  rgb C 48 "$gnohj_color07"
  rgb T 38 "${gnohj_text:-$gnohj_color14}"
  rgb U 38 "$gnohj_color04"
  rgb H 38 "$gnohj_color14"
  rgb K 38 "$gnohj_color01"
  rgb F 38 "$gnohj_color03"
  rgb S 38 "$gnohj_color02"
  rgb Y 38 "$gnohj_color05"
  rgb N 38 "$gnohj_color15"
  rgb M 38 "$gnohj_color09"
  rgb R 38 "$gnohj_color11"

  # Padded to the pane width so a background fills the row; ASCII only, so ${#text} is the width in any locale.
  row() {
    local out="" n=0
    while [ $# -gt 0 ]; do
      out+="$1$2"
      n=$((n + ${#2}))
      shift 2
    done
    printf '%s%s%*s\e[0m\n' "$B" "$out" $((cols > n ? cols - n : 0)) ''
  }

  row "$H" " ${1%-colors.sh}"
  printf '%s ' "$B"
  for c in "$gnohj_color11" "$gnohj_color15" "$gnohj_color05" "$gnohj_color02" "$gnohj_color03" "$gnohj_color04" "$gnohj_color01" "$gnohj_color14"; do
    printf '\e[48;2;%d;%d;%dm    ' "0x${c:1:2}" "0x${c:3:2}" "0x${c:5:2}"
  done
  printf '\e[49m%s%*s\e[0m\n' "$B" $((cols > 33 ? cols - 33 : 0)) ''
  printf '%s ' "$B"
  for c in "$gnohj_color07" "$gnohj_color17" "$gnohj_color16" "$gnohj_color13" "$gnohj_color08" "$gnohj_color09" "$gnohj_color24" "$gnohj_color06"; do
    printf '\e[38;2;%d;%d;%dm▀▀▀▀' "0x${c:1:2}" "0x${c:3:2}" "0x${c:5:2}"
  done
  printf '%s%*s\e[0m\n' "$B" $((cols > 33 ? cols - 33 : 0)) ''
  row "$T" ""
  # A short pane, such as the kitty quake, drops the sample text so the wallpaper still has room.
  if [ "$lines" -ge 26 ] || [ ! -f "${wallpaper:-}" ] || ! thumbable; then
    used=17
    row "$F" " ~/.local/share/chezmoi " "$K" "main " "$S" "\$ " "$T" "git status " "$M" "-sb"
    row "$T" ""
    P=$B B=$C
    row "$K" " fn " "$F" "apply" "$H" "(" "$U" "theme" "$H" ": " "$Y" "&Theme" "$H" ") -> " "$Y" "Result" "$H" "<()> {"
    row "$K" "   let " "$U" "bg " "$H" "= " "$U" "theme" "$H" "." "$F" "color" "$H" "(" "$S" '"background"' "$H" "); " "$M" "// lookup"
    row "$F" "   reload" "$H" "(" "$Y" "Surface" "$H" "::" "$U" "Ghostty" "$H" ", " "$N" "120" "$H" ")?;"
    row "$H" " }"
    B=$P
    row "$T" ""
    row "$S" " + foreground = ${gnohj_text:-$gnohj_color14}"
    row "$R" " - background = $gnohj_color10"
    row "$T" ""
  fi
  row "$M" " live $live  " "$M" "(tab toggles)"
  row "$M" " wallpaper  " "$T" "${wallpaper##*/}"

  thumb "$wallpaper" $((cols - 2)) $((lines - used))
}

case "${1:-}" in
--preview)
  preview "$2"
  exit 0
  ;;
--worker)
  worker
  exit 0
  ;;
--image)
  # A video theme from the catalog previews its still, fetched on first look.
  case "$2" in vid:*)
    "$vid" fetch "$HOME/.cache/theme-vid/catalog/${2#vid:}" >/dev/null 2>&1
    wallpaper=$(sed -n 's/^wallpaper="\(.*\)"$/\1/p' "$HOME/.cache/theme-vid/catalog/${2#vid:}" 2>/dev/null)
    image_preview "${wallpaper/\$HOME/$HOME}"
    exit 0
    ;;
  esac
  image_preview "$2"
  exit 0
  ;;
--list)
  top_rows
  exit 0
  ;;
--wallpapers)
  "$gen" --rows
  "$gen" --unused | while IFS= read -r path; do printf '%s\t%s\n' "${path##*/}" "$path"; done
  [ -x "$vid" ] && "$vid" available 2>/dev/null | while IFS= read -r n; do printf '\e[36m▶\e[m %s\tvid:%s\n' "${n%-colors.sh}" "$n"; done
  exit 0
  ;;
--refresh)
  fetch
  exec "$0" --wallpapers
  ;;
--match-toggle)
  if [ -e "$state/match" ]; then rm -f "$state/match"; else : >"$state/match"; fi
  exit 0
  ;;
--wall-header)
  wall_header
  exit 0
  ;;
--delete-theme)
  [ -e "$list/$2" ] || exit 0
  if [ "$2" = "$(cat "$state/origin" 2>/dev/null)" ]; then
    msg="${2%-colors.sh} is the active theme; switch to another first."
  elif ! grep -qE '^# (Generated from .* by theme-from-wallpaper|Video theme from .* by theme-vid)\.$' "$list/$2"; then
    msg="${2%-colors.sh} is a built-in theme, so it stays."
  else
    printf '\n  Delete the %s theme and its wallpaper? [y/N] ' "${2%-colors.sh}" >/dev/tty
    read -rsn1 key </dev/tty
    [[ "$key" == [yY] ]] || exit 0
    # The row under the cursor is the one being previewed live, so the theme from before the picker goes back on first.
    revert
    msg=$("$gen" --delete-theme "$2" 2>&1) && exit 0
  fi
  printf '\n  %s  Press any key.' "$msg" >/dev/tty
  read -rsn1 </dev/tty
  exit 0
  ;;
--toggle)
  if [ -e "$state/live-off" ]; then rm -f "$state/live-off"; else
    : >"$state/live-off"
    revert
  fi
  exit 0
  ;;
esac

if ! command -v fzf &>/dev/null; then
  echo "fzf is not installed. Please install it first."
  exit 1
fi

if [ -f "${1:-}" ]; then
  THEME_NEW=$("$gen" "$1") || exit 1
  export THEME_NEW
  set --
fi

cur=$(current)
mkdir -p "$state"
rmdir "$lock" 2>/dev/null
rm -f "$state/want"
printf '%s' "$cur" >"$state/origin"
export COLORSCHEME_FILTER="${1:-}"
favs=$("$gen" --favorites 2>/dev/null)
rows=$(top_rows)
schemes=$(grep -v -e "^$new_row"$'\t' -e '^/' <<<"$rows")
if [ -z "$schemes" ]; then
  echo "No color scheme scripts found in $list."
  exit 1
fi
trap revert EXIT
trap 'exit 129' HUP INT TERM

# A star moves its row, so the cursor steps to the row after it, or before it at the end, and --track follows that one.
# shellcheck disable=SC2016
next_row='transform([ "$FZF_POS" -lt "$FZF_MATCH_COUNT" ] && echo "pos($((FZF_POS + 1)))" || echo "pos($((FZF_POS - 1)))")'
# Open on the scheme below the new-theme row and favorites; with no active or new scheme, stay on the new-theme row so opening repaints nothing.
pos=1
if [ -f "$list/${THEME_NEW:-}" ] || [ -f "$list/$cur" ]; then pos=$((2 + $(grep -c . <<<"$favs"))); fi
sel=$(printf '%s\n' "$rows" |
  FZF_VIM_HEADER="${2:-Select a Color Scheme}"$'\n'"space stars, x deletes, ⇣ animates once picked" \
    FZF_VIM_NORMAL_BINDS="tab:execute-silent($0 --toggle)+refresh-preview"$'\n'"space:execute-silent('$gen' --favorite {1})+$next_row+reload-sync('$0' --list)"$'\n'"x:execute('$0' --delete-theme {1})+reload-sync('$0' --list)" \
    "$HOME/.local/bin/fzf-vim.sh" --prompt="${3:-Theme > }" \
    --color "$fzf_colors" --track --id-nth 1 --bind "start:reload-sync('$0' --list)" \
    --ansi --delimiter '\t' --with-nth 2 --ellipsis '…' --bind "load:pos($pos)+unbind(load)" --preview "$0 --preview {1}" --preview-window 'right:55%:border-left')
rc=$?
sel="${sel%%$'\t'*}"
# fzf-vim.sh runs fzf with --no-clear, which leaves the terminal on the alternate screen; step off it so a shell prompt does not draw over the picker.
leave_screen() { printf '\e[?1049l' >/dev/tty 2>/dev/null; }
leave_screen

if [ "$rc" = 0 ] && [ "$sel" = "$new_row" ]; then
  revert
  trap - EXIT
  unset THEME_NEW
  printf 'Finding wallpapers online...\n' >/dev/tty 2>/dev/null
  fetch
  # Space stars in place: the reload redraws the stars and --id-nth keeps the cursor on the same row. r and c keep the old list up until the new batch is in, and load redraws the header from it.
  finding="change-header(Finding new wallpapers...)+reload-sync('$0' --refresh)"
  img=$("$0" --wallpapers |
    FZF_VIM_HEADER=$(wall_header) FZF_VIM_NORMAL_BINDS="space:execute-silent('$gen' --favorite {2})+reload-sync('$0' --wallpapers)"$'\n'"r:$finding"$'\n'"c:execute-silent('$0' --match-toggle)+$finding" \
      "$HOME/.local/bin/fzf-vim.sh" --prompt="Wallpaper > " --bind "start:reload-sync('$0' --wallpapers)" --bind "load:transform-header('$0' --wall-header)" --track --id-nth 2 \
      --color "$fzf_colors" --ansi --wrap --delimiter '\t' --with-nth 1 --preview "$0 --image {2}" --preview-window 'right:55%:border-left')
  rc=$?
  leave_screen
  [ "$rc" = 130 ] && exit 130
  img="${img#*$'\t'}"
  if [[ "$img" == vid:* ]]; then
    "$vid" add "${img#vid:}" && THEME_NEW="${img#vid:}" && export THEME_NEW
  elif [ -n "$img" ]; then
    if THEME_NEW=$("$gen" "$img"); then
      export THEME_NEW
    else
      echo "Press any key."
      read -rsn1
    fi
  fi
  exec "$0" "$@"
fi

if [ "$rc" = 0 ] && [[ "$sel" == /* ]] && [ -f "$sel" ]; then
  revert
  trap - EXIT
  if THEME_NEW=$("$gen" "$sel"); then
    export THEME_NEW
  else
    echo "Press any key."
    read -rsn1
  fi
  exec "$0" "$@"
fi

if [ "$rc" = 0 ] && [ -f "$list/$sel" ]; then
  settle
  trap - EXIT
  "$setter" "$sel"
  exit
fi
exit "$rc"
