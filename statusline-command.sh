#!/bin/bash
input=$(cat)

# Parse the whole status payload in one pass (no jq on this host).
parsed=$(printf '%s' "$input" | python3 -c '
import sys, json
try: d = json.load(sys.stdin)
except Exception: d = {}
def s(x): return "" if x is None else str(x)
# Percentages may be floats; the shell compares them as integers.
def pct(x):
    try: return str(int(round(float(x))))
    except (TypeError, ValueError): return ""
cwd     = (d.get("workspace") or {}).get("current_dir") or d.get("cwd") or ""
model   = (d.get("model") or {}).get("display_name") or ""
effort  = (d.get("effort") or {}).get("level") or ""
cost    = (d.get("cost") or {}).get("total_cost_usd")
added   = (d.get("cost") or {}).get("total_lines_added")
removed = (d.get("cost") or {}).get("total_lines_removed")
ctx     = (d.get("context_window") or {}).get("used_percentage")
five    = ((d.get("rate_limits") or {}).get("five_hour") or {}).get("used_percentage")
seven   = ((d.get("rate_limits") or {}).get("seven_day") or {}).get("used_percentage")
print(cwd); print(model); print(effort)
print("" if cost is None else "%.2f" % cost)
print(s(added)); print(s(removed))
print(pct(ctx)); print(pct(five)); print(pct(seven))
' 2>/dev/null)

{ read -r cwd; read -r model; read -r effort; read -r cost; read -r added; read -r removed; read -r ctx; read -r five; read -r seven; } <<EOF2
$parsed
EOF2

# Fallback if python3 is unavailable.
[ -z "$cwd" ] && cwd=$(printf '%s' "$input" | sed -n 's/.*"current_dir"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p')
[ -z "$cwd" ] && cwd="$PWD"

# Flat line in the tmux/nvim palette: one line on the terminal background.
fg() { printf '\033[38;2;%d;%d;%dm' "$1" "$2" "$3"; }
TX=$(fg 212 206 196); DIM=$(fg 153 145 135); DIMMER=$(fg 98 91 83)   # #d4cec4 #999187 #625b53
BLUE=$(fg 143 171 196); CREAM=$(fg 230 214 186)                      # #8fabc4 #e6d6ba
GREEN=$(fg 134 189 128); ORANGE=$(fg 210 154 92); RED=$(fg 217 133 120)
RESET=$'\033[0m'
SEP="${DIMMER}│${TX}"

# Colour a percentage: <50 green, 50-79 orange, >=80 red.
pct_color() { if [ "$1" -ge 80 ]; then printf '%s' "$RED"; elif [ "$1" -ge 50 ]; then printf '%s' "$ORANGE"; else printf '%s' "$GREEN"; fi; }

# git branch + dirty state (read-only)
git_seg=""
if git -C "$cwd" --no-optional-locks rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  branch=$(git -C "$cwd" --no-optional-locks symbolic-ref --short HEAD 2>/dev/null \
        || git -C "$cwd" --no-optional-locks rev-parse --short HEAD 2>/dev/null)
  if [ -n "$branch" ]; then
    dirty=""
    [ -n "$(git -C "$cwd" --no-optional-locks status --porcelain 2>/dev/null)" ] && dirty="${ORANGE}*"
    git_seg=" ${GREEN} ${branch}${dirty}"
  fi
fi

# $HOME -> ~ (literal, no re-expansion)
if [ "${cwd#$HOME}" != "$cwd" ]; then display_path="~${cwd#$HOME}"; else display_path="$cwd"; fi

# Segments (each omitted if its field is empty)
out="${TX}${display_path}${git_seg}"
[ -n "$model$effort" ] && out="${out}  ${SEP} ${CREAM}${model}${DIM}${effort:+ $effort}"
use=""
[ -n "$ctx" ]   && use="${use} ${DIM}ctx $(pct_color "$ctx")${ctx}%"
[ -n "$five" ]  && use="${use}  ${DIM}5h $(pct_color "$five")${five}%"
[ -n "$seven" ] && use="${use}  ${DIM}7d $(pct_color "$seven")${seven}%"
[ -n "$use" ] && out="${out}  ${SEP}${use}"
cost_seg=""
[ -n "$cost" ] && cost_seg=" ${DIM}\$${TX}${cost}"
[ -n "$added$removed" ] && cost_seg="${cost_seg} ${GREEN}+${added:-0}${DIM}/${RED}-${removed:-0}"
[ -n "$cost_seg" ] && out="${out}  ${SEP}${cost_seg}"

printf '%s%s\n' "$out" "$RESET"
