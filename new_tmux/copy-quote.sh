#!/usr/bin/env bash
# copy-quote.sh <single|double|back> <pane_id> [yank]
# Copy mode "inner quotes" text object (vim's i' i" i`): selects the text between the quote pair around the cursor on this line
# (or the next pair after it, like vim); with `yank` it also copies it to the system clipboard and leaves copy mode.
# tmux has no text objects, so the span is computed here and the cursor / selection are driven with send -X.
exec python3 -I - "$@" <<'PY'
import subprocess, sys
kind, pane = sys.argv[1], sys.argv[2]
yank = len(sys.argv) > 3 and sys.argv[3] == "yank"
q = {"single": "'", "double": '"', "back": "`"}[kind]
def tmux(*a):
    return subprocess.run(["tmux", *a], capture_output=True, text=True).stdout
line = tmux("display", "-p", "-t", pane, "#{copy_cursor_line}").rstrip("\n")
x = int(tmux("display", "-p", "-t", pane, "#{copy_cursor_x}") or 0)
pos, i = [], 0
while i < len(line):
    if line[i] == "\\": i += 2; continue          # an escaped quote does not count
    if line[i] == q: pos.append(i)
    i += 1
pairs = list(zip(pos[0::2], pos[1::2]))
hit = next((p for p in pairs if p[0] <= x <= p[1]), None) or next((p for p in pairs if p[0] > x), None)
if not hit or hit[1] - hit[0] < 2:
    tmux("display-message", "-t", pane, "no text between the " + q + " quotes")
    sys.exit(0)
a, b = hit[0] + 1, hit[1] - 1                       # first and last character inside
def send(*c): tmux("send-keys", "-t", pane, "-X", *c)
def right(n):
    if n > 0: tmux("send-keys", "-t", pane, "-N", str(n), "-X", "cursor-right")
send("clear-selection"); send("start-of-line"); right(a)
send("begin-selection"); right(b - a)
if yank: send("copy-pipe-and-cancel", "wl-copy 2>/dev/null || xclip -selection clipboard")
PY
