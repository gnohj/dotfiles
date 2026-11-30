#!/usr/bin/env bash
# Agent quota: remaining Claude and Codex windows plus a single collapsed GitHub Copilot model-usage row.

export PATH="/opt/homebrew/bin:$PATH"

source "$HOME/.config/sketchybar/config/colors.sh"

CACHE="$HOME/.logs/sketchybar/agent_quota.tsv"
PAINT="$HOME/.config/sketchybar/items/widgets/agent-quota-icon.sh"
mkdir -p "$(dirname "$CACHE")"

# sketchybar runs from launchd with a minimal PATH, so fall back to the real binary rather than a mise shim.
QUOTA_AXI="$(command -v quota-axi 2>/dev/null || true)"
[ -n "$QUOTA_AXI" ] || QUOTA_AXI="$HOME/.local/share/mise/installs/npm-quota-axi/latest/bin/quota-axi"

RESET_FMT='
def reset_in($s):
  if ($s // "") == "" then ""
  else ($s | sub("\\.[0-9]+"; "") | sub("\\+00:00$"; "Z")) as $c
  | ($c | try fromdateiso8601 catch null) as $e
  | if $e == null or $e <= 0 then ""
    else (($e - now) | floor) as $d
    | if $d <= 0 then "now"
      elif $d < 3600 then "\($d / 60 | floor)m"
      elif $d < 86400 then "\($d / 3600 | floor)h\((($d % 3600) / 60) | floor)m"
      else "\($d / 86400 | floor)d\((($d % 86400) / 3600) | floor)h" end
    end
  end;'

# Only the work config dir holds a Claude Code OAuth blob; personal uses a token quota-axi cannot read.
claude_rows=$(printf '%s' "$(CLAUDE_CONFIG_DIR="$HOME/.claude-work" "$QUOTA_AXI" --provider claude --json 2>/dev/null || true)" | jq -r "$RESET_FMT"'
  .providers[]?
  | select(.provider == "claude")
  | .windows[]?
  | select(.percentRemaining != null)
  | ["Claude work", .label, (.percentRemaining | tostring), reset_in(.resetsAt)]
  | @tsv' 2>/dev/null || true)

# Copilot business seats expose consumed credits, not reliable remaining headroom.
COPILOT_CREDITS="$HOME/.local/bin/copilot-credits"
cop_rows=""
if [ -x "$COPILOT_CREDITS" ]; then
  cop_rows=$("$COPILOT_CREDITS" --json 2>/dev/null | jq -r "$RESET_FMT"'
    (.snapshots.premium_interactions.credits_used // 0) as $c
    | ((.reset // "") | if . == "" then "" else . + "T00:00:00Z" end) as $riso
    | ["GitHub Copilot", "premium", "\($c)cr", reset_in($riso)]
    | @tsv' 2>/dev/null || true)
fi

# Ignore stale Codex snapshots because signed-out zeroes mean unknown, not exhausted.
codex_rows=$(printf '%s' "$("$QUOTA_AXI" --provider codex --json 2>/dev/null || true)" | jq -r "$RESET_FMT"'
  .providers[]?
  | select(.provider == "codex")
  | select((.state.stale // false) | not)
  | .windows[]?
  | select(.percentRemaining != null)
  # Model-scoped Codex windows carry the model name; only the plan week is unqualified.
  | (if .id == "weekly" then "week"
     elif (.id | endswith(":5h")) then "Spark session"
     elif (.id | endswith(":7d")) then "Spark week"
     else empty end) as $w
  | ["Codex", $w, (.percentRemaining | tostring), reset_in(.resetsAt)]
  | @tsv' 2>/dev/null || true)

# Only live personal source; u.fh/u.sd are percent USED and it records no Fable field.
PU="$HOME/Library/Application Support/Claude/plan-usage-history.json"
personal=$(jq -r '
  (.samples[-1] // empty)
  | select((now - (.t / 1000)) < 21600)
  | "Claude personal\tsession\t\(100 - (.u.fh // 0))\t",
    "Claude personal\tweek\t\(100 - (.u.sd // 0))\t",
    "Claude personal\tFable week\t-\t"' "$PU" 2>/dev/null || true)

# The statusline's own rate_limits, persisted per account by claude-usage-pct, win over both reads above while under 6h old.
statusline_rows() {
  local acct="$1" win label f used reset_at
  for win in five_hour seven_day; do
    used=""
    case "$win" in five_hour) label=session ;; *) label=week ;; esac
    f="$HOME/.logs/sketchybar/claude_pct_${acct}_${win}"
    [ -n "$(find "$f" -mmin -360 2>/dev/null)" ] || continue
    reset_at=$(cat "$HOME/.logs/sketchybar/claude_reset_${acct}_${win}" 2>/dev/null)
    case "$reset_at" in '' | *[!0-9]*) ;; *) [ "$reset_at" -gt "$(date +%s)" ] || used=0 ;; esac
    [ -n "${used:-}" ] || used=$(cat "$f")
    case "$used" in '' | *[!0-9.]*) continue ;; esac
    printf 'Claude %s\t%s\t%s\t\n' "$acct" "$label" "$(awk -v u="$used" 'BEGIN { r = 100 - u; if (r < 0) r = 0; printf "%d", r + 0.5 }')"
  done
}
for acct in personal work; do
  live=$(statusline_rows "$acct")
  [ -n "$live" ] || continue
  claude_rows=$(printf '%s\n' "$claude_rows" | grep -v "^Claude $acct	" || true)
  personal=$(printf '%s\n' "$personal" | grep -v "^Claude $acct	" || true)
  claude_rows=$(printf '%s\n%s' "$claude_rows" "$live")
done

all=$(printf '%s\n%s\n%s\n%s\n' "$claude_rows" "$cop_rows" "$codex_rows" "$personal" | grep -v '^[[:space:]]*$' || true)

# Throttled providers keep last-known rows marked stale rather than vanishing; only Claude/Copilot carry over, so dropped ones age out instead of lingering.
if [ -n "$all" ] && [ -s "$CACHE" ]; then
  all=$(awk -F'\t' -v OFS='\t' '
    FNR == NR { seen[$1] = 1; print; next }
    !($1 in seen) && ($1 ~ /^Claude/ || $1 == "GitHub Copilot" || $1 == "Codex") { $4 = "stale"; print }' <(printf '%s\n' "$all") "$CACHE")
fi

if [ -z "$all" ]; then
  : >"$CACHE"
  [ "${AGENT_QUOTA_OUTPUT_ONLY:-}" = 1 ] && exit 0
  "$PAINT" "$GREY"
  exit 0
fi

# Fill the RESETS column for Claude rows from the epochs claude-usage-reset captured live (session -> five_hour, week -> seven_day).
fmt_reset_epoch() {
  local target="$1" d
  case "$target" in '' | *[!0-9]*) printf ''; return ;; esac
  d=$((target - $(date +%s)))
  if [ "$d" -le 0 ]; then printf 'now'
  elif [ "$d" -lt 3600 ]; then printf '%dm' $((d / 60))
  elif [ "$d" -lt 86400 ]; then printf '%dh%dm' $((d / 3600)) $(((d % 3600) / 60))
  else printf '%dd%dh' $((d / 86400)) $(((d % 86400) / 3600)); fi
}
captured_reset() {
  local acct win
  case "$1" in "Claude personal") acct=personal ;; "Claude work") acct=work ;; *) return ;; esac
  case "$2" in session) win=five_hour ;; week) win=seven_day ;; *) return ;; esac
  local f="$HOME/.logs/sketchybar/claude_reset_${acct}_${win}"
  [ -f "$f" ] && fmt_reset_epoch "$(cat "$f")"
}
all=$(printf '%s\n' "$all" | while IFS=$'\t' read -r prov win pct reset; do
  [ -n "$prov" ] || continue
  # A carried-over row stays marked stale; a fresh reset here would dress its old percentage up as live.
  if [ "$reset" != stale ]; then
    captured=$(captured_reset "$prov" "$win")
    [ -n "$captured" ] && reset="$captured"
  fi
  printf '%s\t%s\t%s\t%s\n' "$prov" "$win" "$pct" "$reset"
done)
all=$(printf '%s\n' "$all" | sort -t"$(printf '\t')" -k1,1 -s)
printf '%s\n' "$all" >"$CACHE"
if [ "${AGENT_QUOTA_OUTPUT_ONLY:-}" = 1 ]; then
  printf '%s\n' "$all"
  exit 0
fi

# A `-` row is uncertainty, not headroom, so it never sets the floor.
low=$(printf '%s\n' "$all" | awk -F'\t' '$3 ~ /^[0-9]+$/ { if (m == "" || $3 < m) m = $3 } END { print (m == "" ? -1 : m) }')

if [ "$low" -lt 0 ]; then
  "$PAINT" "$GREY"
  exit 0
fi

# Same four tiers the popup rows use, driven by the lowest window, so the icon always wears the worst row's colour.
if [ "$low" -le 15 ]; then
  COLOR="$RED"
elif [ "$low" -le 35 ]; then
  COLOR="$ORANGE"
elif [ "$low" -le 60 ]; then
  COLOR="$YELLOW"
elif [ -r "$HOME/.config/work/env" ]; then
  COLOR="$ACCENT"
else
  COLOR="$TEXT"
fi

"$PAINT" "$COLOR"
