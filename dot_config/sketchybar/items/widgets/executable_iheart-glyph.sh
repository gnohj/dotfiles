#!/usr/bin/env bash
# Paints the system group's pill glyph with the iHeart mark in the theme's dark colour, so the accent pill shows through its cutouts.

export PATH="/run/current-system/sw/bin:/opt/homebrew/bin:$PATH"

source "$HOME/.config/sketchybar/config/colors.sh"

SVG="$HOME/.config/sketchybar/items/widgets/iheart.svg"
MARK="${BLACK: -6}"
[[ "$MARK" =~ ^[0-9a-fA-F]{6}$ ]] || exit 1
PNG="$HOME/.cache/sketchybar/iheart-glyph-$MARK.png"

if [ ! -s "$PNG" ] || [ "$SVG" -nt "$PNG" ]; then
  mkdir -p "$(dirname "$PNG")"
  sed "s/@MARK@/#$MARK/g" "$SVG" | magick -background none -density 600 svg:- -resize x28 "png:$PNG.tmp" && mv "$PNG.tmp" "$PNG"
fi

sketchybar -m --set widgets.group_glyph.system icon.background.image="$PNG"
