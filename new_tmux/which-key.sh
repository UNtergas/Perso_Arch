#!/usr/bin/env bash
# The key panel: Alt-e (root binding in tmux.conf) opens it in the middle of the screen next to the status bar, laid out like nvim's which-key, in the status bar's colours
# (70% wide, no border, "key -> description" columns, centred title and footer). It reads ONE key, closes, and hands that key to
# tmux's prefix table, so every prefix binding works as before (including the stock ones that are not listed here).
# Esc closes it. Alt-e again is the same as e (go to window).
# Copy of new_tmux/which-key.sh, lives in ~/.tmux/which-key.sh.
# usage: which-key.sh --open <client_name> <pane_id>   (sizes and opens the popup)
#        which-key.sh <client_name> <pane_id>          (what runs inside the popup)

# the columns: a heading, then "key|description" (keep a description under 36 characters)
c1=("Panes" "h j k l|focus left / down / up / right" "arrows|move the pane (swap)" "H J K L|resize (10% steps)" "=|equal sizes"
    "\\  -|split side by side / stacked" "1..9|jump to pane N" "z|zoom, again to restore" "x  D|close pane / all the others" "b|pane number labels on / off")
c2=("Layout" "a 1|preset: big left | 2 stacked right" "a 2|preset: big top | 2 below" "m 1|focus: this pane big on the left"
    "m 2|focus: this pane on top" "s 1..9|10..90% of its column height" "S 1..9|10..90% of its row width" "c|fill the column, again restores"
    "C|fill the row, again restores" "[  ]|consume / expel from a column")
c3=("Windows" "N|new window" "o  p|previous / next window" "<  >|move window left / right" ".|move window to an index"
    ",|rename window" "e 1..9|jump to window N" "w|tree of sessions and windows" "J  K|send / pull a pane" "&|close the window")
c4=("Session" "d|session picker" "(  )|previous / next session" "\$  X|rename / close session" "Q|detach" "v|copy mode (q or v again leaves)"
    "g|notifications" "r|resize mode" "R|reload ~/.tmux.conf" ":|command line" "?|every key binding")
CELL=46 KEYW=7 # width of one column, and of its right-aligned key

layout() { # $1 = popup width: fills cols[] with the names of the lists stacked in each column
  if [ "$1" -ge $((CELL * 4 + 2)) ]; then cols=("c1" "c2" "c3" "c4")
  elif [ "$1" -ge $((CELL * 2 + 2)) ]; then cols=("c1 c2" "c3 c4")
  else cols=("c1 c2 c3 c4"); fi
}
build() { # $1 = column number: fills lines[] with "type|key|description"
  local name first=1 item
  lines=()
  for name in ${cols[$1]}; do
    local -n list=$name
    [ "$first" = 1 ] || lines+=("gap||")
    first=0
    lines+=("head||${list[0]}")
    for item in "${list[@]:1}"; do lines+=("key|${item%%|*}|${item#*|}"); done
    unset -n list
  done
}
height() { # the tallest column, plus title, gaps and footer
  local i max=0
  for i in "${!cols[@]}"; do build "$i"; [ ${#lines[@]} -gt "$max" ] && max=${#lines[@]}; done
  echo $((max + 4))
}

if [ "$1" = --open ]; then
  client=$2 pane=$3
  read -r w h < <(tmux display-message -p -c "$client" '#{client_width} #{client_height}')
  # 70% of the client, centred; wider only when 70% cannot hold two columns. -y S is the line next to the status bar:
  # the panel sits at the bottom or the top, wherever the status line is.
  pw=$((w * 70 / 100))
  [ "$pw" -lt $((CELL * 2 + 2)) ] && pw=$w
  layout "$pw"
  rows=$(height)
  [ "$rows" -gt $((h - 1)) ] && rows=$((h - 1))
  exec tmux display-popup -c "$client" -t "$pane" -E -B -x C -y S -w "$pw" -h "$rows" -s "bg=#2c2a28,fg=#d4cec4" \
    "$HOME/.tmux/which-key.sh '$client' '$pane'"
fi

client=$1 pane=$2
tmux set -g @popup 1 \; refresh-client -S 2>/dev/null
trap 'tmux set -gu @popup \; refresh-client -S 2>/dev/null' EXIT

# the status bar's colours: the accent is the default (NORMAL) colour of its mode label (@mode_fg in tmux.conf)
D=$'\e[0m' K=$'\e[1;38;2;143;171;196m' T=$'\e[38;2;212;206;196m' G=$K
S=$'\e[38;2;98;91;83m' H=$K M=$'\e[38;2;153;145;135m'

width=$(tput cols)
layout "$width"
total=$(height)
margin=$(((width - CELL * ${#cols[@]}) / 2)); [ "$margin" -lt 0 ] && margin=0
screen=()
for i in "${!cols[@]}"; do
  build "$i"
  for ((r = 0; r < total - 4; r++)); do
    IFS='|' read -r type key desc <<<"${lines[r]:-gap||}"
    [ "$type" = key ] && desc=${lines[r]#key|*|} # a description may contain "|" itself
    case $type in
      head) printf -v cell '%*s   %s+%s%s%*s' $KEYW '' "$G" "$desc" "$D" $((CELL - KEYW - 4 - ${#desc})) '' ;;
      key) desc=${desc:0:CELL-KEYW-4}
           printf -v cell '%s%*s%s %s\u279c%s %s%s%s%*s' "$K" $KEYW "$key" "$D" "$S" "$D" "$T" "$desc" "$D" $((CELL - KEYW - 3 - ${#desc})) '' ;;
      *) printf -v cell '%*s' $CELL '' ;;
    esac
    screen[r]+=$cell
  done
done
centre() { printf '%*s%s' $(((width - $2) / 2)) '' "$1"; } # $2 = visible length of $1
printf '\e[?25l\e[2J\e[H'
centre "$H Alt-e $D" 7; printf '\n\n'
for line in "${screen[@]}"; do printf '%*s%s\n' $margin '' "$line"; done
printf '\n'
centre "${K}esc$D ${M}close$D" 9 # no newline after the last line: it would scroll the title away

IFS= read -rsn1 k || exit 0
case "$k" in
  $'\e')
    IFS= read -rsn2 -t 0.05 rest
    case "$rest" in
      "")        exit 0 ;;
      "[A"|"OA") name=Up ;;
      "[B"|"OB") name=Down ;;
      "[C"|"OC") name=Right ;;
      "[D"|"OD") name=Left ;;
      q*)        name=q ;; # Alt-q = q: the pane numbers overlay (Alt-e, then Alt-q)
      e*)        name=e ;; # Alt-e again = the same as e: the go-to-window dialog (a second Alt-e without letting go of Alt)
      *)         exit 0 ;;
    esac ;;
  " ")  name=Space ;;
  "")   exit 0 ;;
  *)    name=$k ;;
esac
q=$(printf '%q' "$name")
tmux run-shell -b "sleep 0.1; tmux switch-client -c '$client' -T prefix; tmux send-keys -K -c '$client' -- $q"
