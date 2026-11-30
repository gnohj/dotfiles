#!/usr/bin/env bash
# Paints the agent_quota icon one colour (0xAARRGGBB): a robot glyph, or on the work Mac the iHeart mark rendered in that colour.

export PATH="/run/current-system/sw/bin:/opt/homebrew/bin:$PATH"

source "$HOME/.config/sketchybar/config/colors.sh"

COLOR="$1"
[[ "$COLOR" =~ ^0x[0-9a-fA-F]{8}$ ]] || exit 1

if [ ! -r "$HOME/.config/work/env" ]; then
  sketchybar -m --set agent_quota icon.color="$COLOR"
  exit 0
fi

SVG="$HOME/.config/sketchybar/items/widgets/iheart.svg"
HEX="${COLOR: -6}"
MARK="${BLACK: -6}"
PNG="$HOME/.cache/sketchybar/iheart-$HEX-$MARK.png"

if [ ! -s "$PNG" ] || [ "$SVG" -nt "$PNG" ]; then
  mkdir -p "$(dirname "$PNG")"
  sed -e "s/@FILL@/#$HEX/g" -e "s/@MARK@/#$MARK/g" "$SVG" | magick -background none -density 600 svg:- -resize 32x32 "png:$PNG.tmp" && mv "$PNG.tmp" "$PNG"
fi

sketchybar -m --set agent_quota icon.color="$COLOR" icon.background.image="$PNG"
