#!/bin/bash
# quick-terminal-bar.sh OWNER [WAIT_SECONDS] - hide sketchybar while OWNER's top-edge panel (Rex, kitty-quick-access, Baby Menu Sidebar) is on screen, so the panel has the top edge to itself; WAIT_SECONDS (default 2) is how long to wait for the panel to appear.
export PATH="/run/current-system/sw/bin:/opt/homebrew/bin:/usr/bin:/bin:$PATH"
owner=$1
wait_seconds=${2:-2}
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
osascript -l JavaScript - "$owner" "$wait_seconds" <<'JXA'
ObjC.import("CoreGraphics");
function run([owner, waitSeconds]) {
  const list = (option, id) => ObjC.deepUnwrap(ObjC.castRefToObject($.CGWindowListCopyWindowInfo(option, id)));
  const find = () => list($.kCGWindowListOptionOnScreenOnly, 0).find((w) => w.kCGWindowOwnerName === owner && w.kCGWindowLayer > 0);
  let id = 0;
  for (let i = 0; i < waitSeconds * 20 && !id; i++) {
    const panel = find();
    if (panel) id = panel.kCGWindowNumber;
    else delay(0.05);
  }
  while (id && list($.kCGWindowListOptionIncludingWindow, id).some((w) => w.kCGWindowIsOnscreen)) delay(0.1);
}
JXA
