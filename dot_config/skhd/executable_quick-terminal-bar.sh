#!/bin/bash
# quick-terminal-bar.sh OWNER - hide sketchybar while OWNER's quick terminal panel (Rex, kitty-quick-access) is on screen, so the panel has the top edge to itself.
export PATH="/run/current-system/sw/bin:/opt/homebrew/bin:/usr/bin:/bin:$PATH"
owner=$1
watchers="${TMPDIR:-/tmp}/quick-terminal-bar"
watcher="$watchers.$owner.pid"

[[ -f $watcher ]] && kill -0 "$(<"$watcher")" 2>/dev/null && exit 0
echo $$ >"$watcher"

restore() {
  rm -f "$watcher"
  for other in "$watchers".*.pid; do
    [[ -f $other ]] && kill -0 "$(<"$other")" 2>/dev/null && return
  done
  sketchybar --bar hidden=off
}
trap restore EXIT

sketchybar --bar hidden=on
osascript -l JavaScript - "$owner" <<'JXA'
ObjC.import("CoreGraphics");
function run([owner]) {
  const list = (option, id) => ObjC.deepUnwrap(ObjC.castRefToObject($.CGWindowListCopyWindowInfo(option, id)));
  const find = () => list($.kCGWindowListOptionOnScreenOnly, 0).find((w) => w.kCGWindowOwnerName === owner && w.kCGWindowLayer > 0);
  let id = 0;
  for (let i = 0; i < 40 && !id; i++) {
    const panel = find();
    if (panel) id = panel.kCGWindowNumber;
    else delay(0.05);
  }
  while (id && list($.kCGWindowListOptionIncludingWindow, id).some((w) => w.kCGWindowIsOnscreen)) delay(0.1);
}
JXA
