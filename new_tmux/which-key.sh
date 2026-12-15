#!/usr/bin/env bash
# The key dropdown: Alt-e (root binding in tmux.conf) opens this in a popup under the status bar. It lists the keys,
# reads ONE key, closes, and hands that key to tmux's prefix table, so every prefix binding works as before
# (including the stock ones that are not listed here). Esc closes it. Alt-e again is the same as e (go to window).
# Copy of new_tmux/which-key.sh, lives in ~/.tmux/which-key.sh. usage: which-key.sh <client_name> <pane_id>
client=$1 pane=$2
tmux set -g @popup 1 \; refresh-client -S 2>/dev/null
trap 'tmux set -gu @popup \; refresh-client -S 2>/dev/null' EXIT

B=$'\e[1m' D=$'\e[0m' H=$'\e[1;38;2;75;140;216m' K=$'\e[1;38;2;211;218;227m' G=$'\e[38;2;110;119;135m'
row() { printf '  %s%-13s%s %s\n' "$K" "$1" "$D" "$2"; }
sec() { printf ' %s%s%s\n' "$H" "$1" "$D"; }
printf ' %sAlt-e%s  %s(press a key, Esc closes)%s\n' "$B" "$D" "$G" "$D"
sec "Presets (here if 1 pane, else new window)"
row "a  1"       "big one left 65% | 2 stacked right 35%"
row "a  2"       "one on top 70% | 2 side by side below"
sec "Panes"
row "h j k l"    "focus left / down / up / right"
row "arrows"     "move the pane (swap with its neighbour)"
row "H J K L"    "resize (10% steps)"
row "="          "equal sizes for the whole window"
row "\\  -"      "split side by side / stacked"
row "1..9"       "jump to pane N (the numbers q / Alt-q shows)"
row "z"          "zoom, again to restore"
row "x  D"       "close the pane / close all the other panes"
row "s 1..9"     "this pane takes 10%..90% of its column height"
row "S 1..9"     "this pane takes 10%..90% of its row width"
row "m"          "focus mode: pane big on the left"
row "n"          "focus mode: pane on top, others below"
row "c"          "fill the column (COLUMN), again to restore"
row "C"          "fill the row (ROW), again to restore"
row "[  ]"       "consume into / expel from a column"
row "b"          "pane number labels on / off (off by default)"
sec "Windows"
row "N"          "new window (name dialog)"
row "o  p"       "previous / next window"
row "<  >"       "move this window left / right (repeat: < < <)"
row "."          "move this window to an index (prompt)"
row ","          "rename window"
row "e  1..9"     "jump to window N (e or Alt-e again, then the number)"
row "w"          "tree of sessions and windows"
row "J  K"       "move this pane to another window / pull a pane here"
row "&"          "close the window"
sec "Sessions and other"
row "Q"          "detach"
row "d  ( )"     "session picker / previous / next"
row "\$  X"      "rename / close session"
row "v"          "copy mode (v select, y copy, q leave)"
row "g"          "notifications (the bell in the status bar)"
row "r"          "resize mode (hjkl, = equal, Esc)"
row "R"          "reload ~/.tmux.conf"
row ":"          "tmux command line (suggestions, Tab completes)"
row "?"          "every key binding"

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
