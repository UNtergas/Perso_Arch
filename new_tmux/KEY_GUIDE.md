# tmux

Config: `tmux.conf` (live copy: `~/.tmux.conf`). Tested on tmux 3.8 in Alacritty.
The status bar is at the bottom, a powerline / evil mix on one background (clearly lighter than the page, so it stands out and does not look like the nvim lualine). At the left is the session name in a grey slanted block, then the bell, then the window tabs right after it. The window tabs are flat dim text; the current one is a grey block with a notch `>` on its left and an arrow `>` on its right and bold text in the mode colour (it changes with the mode), no underline. At the right are the pane count and the running command (nvim, zsh, claude ...), the clock and the mode word in a filled slanted block in the mode colour (blue normal, light yellow prefix, yellow copy, green zoom, peach resize). Its icons and the arrow / slant shapes need a Nerd Font.

## Install

```sh
mkdir -p ~/.tmux && cp new_tmux/pane-col.sh new_tmux/which-key.sh new_tmux/ask-name.sh new_tmux/dialog.sh new_tmux/flash.py ~/.tmux/ && chmod +x ~/.tmux/*.sh ~/.tmux/flash.py
cp new_tmux/tmux.conf ~/.tmux.conf
tmux            # or: tmux new -As dev   (attach to "dev", or create it)
```

`pane-col.sh` (`[` / `]`), `which-key.sh` (the `Alt-e` panel) `ask-name.sh` (the new-window name dialog, needs `fzf`) and `dialog.sh` (rename, close and command popups) must be in `~/.tmux/`.
`SETUP_FOR_CLAUDE.md` has the full steps, the checks and the rules for changing the config.

Reload in a running session: `Alt-e R`. A tmux server that is already
running keeps its old config until you reload or `tmux kill-server`.

## The prefix is Alt-e (it opens a key panel)

Every key below is pressed after `Alt-e` (release, then press the key).
Alt-e is unused by nvim, kvim, zsh, Alacritty and niri. Not `Alt-k` (nvim/kvim
half page up), not `C-Space` (Alacritty sends the same NUL for Ctrl+\`).

Pressing `Alt-e` opens a panel next to the status bar (bottom or top, wherever the bar is), centred and 70% of the width,
styled like nvim's which-key: columns of `key ➜ description`. Press a key and it runs; `Esc` closes the panel. Keys that are
not listed (the stock ones in this guide) work too: the panel passes any key on to tmux. `Alt-e Alt-e` is the same
as `Alt-e e` (the go-to-window dialog); a literal Alt-e can no longer be sent to a program. While the panel is open
the mode label in the status bar shows `PREFIX`.

How it works: the real tmux prefix is switched off (`prefix None`). `Alt-e` is an
ordinary key bound to a popup running `~/.tmux/which-key.sh`, which reads one key
and hands it to tmux's prefix table. So every "prefix + key" binding is unchanged.

## Presets

| Keys | Does |
|---|---|
| `a` then `1` | 3 terminals: one big terminal on the left (65%), 2 stacked on the right (35%) |
| `a` then `2` | 3 terminals: one on top (70% of the height), 2 side by side below it (30%) |

If the current window has a single pane, the preset turns that window into the layout: the pane you are in
stays and 2 more are added. If the window already has several panes, it is not touched and the preset opens a
new window instead. It opens the same name dialog first (prefilled `side` for `a 1`, `stacked` for `a 2`; Esc cancels). Panes start in the current pane's directory;
`a 1` focuses the left terminal, `a 2` the top one. `a` opens a small "layout" dialog first; any key other than 1 or 2 closes it. `d` is the session picker now (detach is `Q`).

## Panes

| Keys | Does |
|---|---|
| `h` `j` `k` `l` | Move focus left / down / up / right |
| `←` `↓` `↑` `→` | Move the pane itself: swaps places with its neighbour in that direction, focus goes with it (repeatable). Wraps around at the edge, and the pane takes the size of the slot it lands in |
| `H` `J` `K` `L` | Resize the pane in steps of 10% of the window (width for `H` / `L`, height for `J` / `K`), repeatable without pressing the prefix again. Same steps as `C-k h/j/k/l` in nvim |
| `=` | Equal sizes for the whole window, at every level: one big pane on the left and two on the right becomes left 50% and right 50%, with the two right panes 50% of the height each. Same idea as `C-k =` in nvim, but no toggle back. Needs `~/.tmux/equalize.sh` and `python3`. Replaces stock `=` (choose a paste buffer) |
| `\` | Split side by side |
| `-` | Split stacked |
| `z` | Zoom this pane to the whole window, again to restore the layout |
| `[` / `]` | Like niri's `Mod+[` / `Mod+]` (consume-or-expel): a pane alone in its column is consumed into the column on the left / right (stacked below that pane). At the edge (no column on that side) it uses the neighbour on the other side, so `[` on the leftmost pane stacks it below the pane to its right. A pane in a stack is expelled into its own full-height column at the left / right edge. col1 \| col2, `[` on col2 gives col1 over col2, `[` again gives col2 \| col1, `]` reverses. Other columns keep their width: a consumed pane frees its width to the column it joins, an expelled pane takes half of its old column's width. Does nothing at the edge. Expelling goes to the window edge, so with 3+ columns it does not land next to its old column. Replaces stock `]` (paste buffer) |
| `m` then `1` | Focus mode: this pane moves to the big 65% slot on the left, all the other panes stack on the right (35%). One way only, no toggle back: use `=` for equal sizes. Only `z`, `c` and `C` toggle. `m` opens a small "focus" dialog first; any key other than 1 or 2 closes it |
| `m` then `2` | Focus mode, top version: this pane moves to the top (70% of the height), all the other panes sit side by side below it (30%). One way only, like `m 1` |
| `c` | Make this pane fill its column (full height); the panes it squeezes show `COLUMN` in the statusline. Press again on the same pane to restore |
| `C` | Make this pane fill its row (95% of the width); the panes it squeezes show `ROW`. Press again on the same pane to restore |
| `s` `N` | This pane takes `N` x 10% of its column's height, `N` = `1`..`9` (`s 3` = 30%, `s 9` = 90%; the other panes in the column share the rest). A small popup asks for the number; any other key cancels. Same column as `c` |
| `S` `N` | Same for the width of its row, like `C`: `S 2` = 20%, `S 5` = 50% |
| | The percentage is of the pane's own row or column, not of the whole window: the group of panes side by side (for `S`) or stacked (for `s`) that it sits in, so in a window with a full-height pane on the right, `S 5` on a bottom-left pane is half of the left area, not half of the window |
| `x` | Close this pane (popup confirmation: y confirms, any other key cancels) |
| `D` | Close all the other panes of this window, keep this one (like `Ctrl-w o` in vim). Popup confirmation shows how many will close: y confirms, any other key cancels. The programs in them end, so an nvim with unsaved changes loses them |
| `b` | Turn the pane numbers on / off for this window. Off by default. When on, every pane has its number (the one `1`..`9`, `q` and `Alt-q` use) on its top border, dark on the active pane |

**Lanes.** The lane of a `c` expansion is the strip of panes that share the pane's columns (they get squeezed); for `C` it is the panes that share its rows. Every pane in the lane shows `COLUMN` (mint) or `ROW` (rose) in the statusline mode label. Expansions whose lanes do not touch live side by side: in a 2x2, `c` on both top panes works. A new expansion whose lane shares a pane with an existing one replaces it (the old one is restored first), so a pane is never under two rules. Pressing `c` / `C` on a squeezed pane makes that pane the expansion instead. `=` forgets all of them. Restoring returns each pane in the lane to its saved size.

`c` does nothing visible on a pane that already fills its column (the big left
terminal of the `a 1` preset): use it on one of the two right terminals. `C` is the same
for rows: use it on one of the two bottom terminals of the `a 2` preset.

### Resize and layouts (stock tmux keys that still work)

| Keys | Does |
|---|---|
| `Ctrl-←` `↓` `↑` `→` | Resize by 1 cell (repeatable) |
| `Alt-←` `↓` `↑` `→` | Resize by 5 cells (repeatable). `H` `J` `K` `L` above resize with vim keys, in 10% steps |
| `Alt-1` | Layout: even-horizontal (all panes side by side) |
| `Alt-2` | Layout: even-vertical (all panes stacked) |
| `Alt-3` / `Alt-4` | Layout: main-horizontal / main-vertical (one big pane, the others in a row / column). They use the sizes set in the config: 70% of the height for `Alt-3`, 65% of the width for `Alt-4` |
| `Alt-5` | Layout: tiled |
| `Alt-6` / `Alt-7` | Layout: main-horizontal-mirrored / main-vertical-mirrored |
| `E` | Spread the panes out evenly |
| `Ctrl-o` / `Alt-o` | Rotate the panes forward / backward |
| `{` / `}` | Swap this pane with the previous / next one |
| `!` | Break this pane out into its own window |
| `;` | Last (previously active) pane |
| `q`, or `Alt-q` | Show big pane numbers in every pane for a moment (press a number to jump to it) |
| `"` / `%` | Stock splits (stacked / side by side). They do not keep the directory, use `-` and `\` |
| `M` | Clear the marked pane |
| `J` | Move this pane to another window: a picker (type to search; `+ new window` makes a window of it), then you follow the pane there. The pane joins that window as a new column. Works across sessions |
| `K` | Pull a pane from another window into this one (picker lists every pane of the other windows: window, running command, folder). The pulled pane lands beside the current one |

`Space` (stock: cycle layouts) is unbound. `Alt-e Space` does nothing.

Divider: only the half of the divider next to the active pane is dark, and the number on each pane's border shows which pane is which (dark on the active one). There is no arrow on the divider any more.

## Windows (tabs)

| Keys | Does |
|---|---|
| `N` | New window in the current directory. A floating name dialog opens first (Enter on an empty name keeps the automatic name, Esc cancels) |
| `o` | Previous window |
| `p` | Next window |
| `<` / `>` | Move this window one place left / right in the window list (swaps with its neighbour, you stay on it). Repeatable without the prefix: `Alt-e < < <`. Does nothing at the ends |
| `1`..`9` | Jump to the pane with that number (the same numbers `q` shows) |
| `e` or `Alt-e` again, then `1`..`9` | Jump to window by number (`Alt-e e 3`, or `Alt-e Alt-e 3` without releasing Alt): a small "go to window" dialog like `N` and `&`, any other key closes it |
| `,` | Rename window in a popup (current name prefilled) |
| `&` | Close the whole window (popup: y confirms, any other key cancels) |
| `w` | Tree of all sessions and windows (`j`/`k`, Enter, `x` kills the highlighted one) |
| `Alt-n` / `Alt-p` | Next / previous window that has an alert (activity, bell) |
| `f` | Find a window by the text in its panes |
| `'` | Jump to a window by number or name (prompt) |
| `.` | Move this window to another index (prompt) |
| `<` / `>` | Menu for the window / pane (swap, kill, rename, mark, ...). The same menus open with a right-click |
| `i` | Show info about the current window |

A dot after a window name means something happened there while you were not looking, and you also get a message: a large coloured dialog in the top left corner of the window for 5 s if you are in tmux (terminal focused; it never takes keys), or a desktop notification if the terminal is not focused. Selecting the window (or refocusing the terminal) clears it. The pane that sent it also gets the same dot after its number on its border (` 2 ● `), and that one stays until you are in that very pane (focus it with a key or a click, or come back to the terminal while it is the active pane), so you can still tell which pane it was. If you are already in that window but in another pane, only the pane dot appears (no tab dot, no message). Green: Claude Code finished, or a shell command that ran 30 s or more succeeded. Orange: Claude needs you. Red: a long shell command failed. Blue: a bell (`\a`) rang. A bell never replaces a green, orange or red dot. Needs `~/.tmux/notify.sh`, the Claude Code `Stop` / `Notification` hooks, and for long commands the block from `new_zsh/notify.zsh` in `~/.zshrc` (threshold: `TMUX_NOTIFY_SECS`, default 30; nvim, ssh, less, man, claude and similar are skipped).

### Notification list (the bell)

The bell at the left of the status line, in front of the user name, keeps every notification. It is white when you have read everything and orange with a count when something is new. `Alt-e g`, or a click on the bell, opens a list under the status bar, newest first: a coloured dot (same colours as the tab dots), how long ago, the text and `session:window`. The count only holds what you have not looked at: visiting a window (or returning to the terminal on it) removes that window's notifications from the count, and opening the list marks all as read. Read notifications stay in the list.

| Key | Does |
|---|---|
| `Enter` | Jump to that window |
| `Ctrl-x` | Remove the highlighted notification |
| `Ctrl-l` | Clear all |
| type | Filter the list |
| `Esc` | Close |

Needs `~/.tmux/notifications.sh` (copy of `new_tmux/notifications.sh`) and `fzf`.

The window name follows the running command (`automatic-rename` is on) until you rename it with `,`.
A window also closes when its last pane closes (`exit`, `Ctrl-D`, or `x`).

## Sessions

| Keys / command | Does |
|---|---|
| `Q` | Detach: leave tmux, everything keeps running |
| `d` | Session picker (was `s`) |
| `(` / `)` | Previous / next session |
| `$` | Rename session in a popup (current name prefilled) |
| `X` | Close this session (popup confirmation) |
| `tmux ls` | List sessions |
| `tmux attach -t NAME` (or `tmux a`) | Resume |
| `tmux kill-session -t NAME` | Close one session for good |
| `tmux kill-server` | Close every session |

Closing the last window of a session ends it.

## Copy mode and clipboard

`Alt-e v` enters copy mode (`Alt-e PageUp` enters it and scrolls up a page). Copy mode stays open until you leave it on purpose: `q`, or `Alt-e v` again. `Esc` and `Ctrl-c` only clear the selection (like leaving visual mode in vim), and copying and scrolling back to the bottom do not leave it either.
The mode uses vi keys. Selecting and copying:

| Keys | Does |
|---|---|
| `v` or `Space` | Start selecting |
| `V` | Select whole lines |
| `iw` (or `v` `i` `w`) | Select the whole word under the cursor, from anywhere inside it (like `viw` in vim; plain `v` then `w` only moves to the next word). The word borders are tmux's `word-separators` |
| `i'` `i"` `` i` `` (or `v` first) | Select the text inside the quotes around the cursor on this line, or the next pair after it (like `vi'` in vim). An escaped quote does not count. Needs `python3` and `~/.tmux/copy-quote.sh` |
| `yy` / `yiw` / `yi'` `yi"` ``yi` `` | Yank the line / the word / the text inside the quotes straight to the system clipboard, without a selection first (`y` alone with nothing selected waits for the next key; with a selection it yanks as before) |
| `Ctrl-v` | Block (rectangle) selection |
| `o` | Jump to the other end of the selection |
| `y` | Copy to the system clipboard and stay in copy mode, the selection is cleared and a `copied` note shows (`wl-copy` on Wayland, `xclip` on X11) |
| `Enter` or `Ctrl-j` | Copy to tmux's own buffer only, stay |
| `A` | Append the selection to the buffer, stay |
| `D` | Copy from the cursor to the end of the line, stay |
| `Esc` / `Ctrl-c` | Clear the selection (stop selecting), stay in copy mode |
| `q` | Leave copy mode. `Alt-e v` leaves too |

Moving and searching in copy mode:

| Keys | Does |
|---|---|
| `h` `j` `k` `l` | Cursor left / down / up / right |
| `w` `b` `e` | Next word / previous word / end of word (`W` `B` `E` for whitespace-separated words) |
| `0` `^` `$` | Start of line / first non-blank / end of line |
| `g` / `G` | Top / bottom of the history |
| `H` `M` `L` | Top / middle / bottom line of the screen |
| `{` / `}` | Previous / next paragraph |
| `%` | Matching bracket |
| `Alt-k` / `Alt-j`, or `Ctrl-u` / `Ctrl-d` | Half page up / down (`Alt-k` / `Alt-j` are the same keys as in nvim) |
| `Ctrl-b` / `Ctrl-f` | Page up / down |
| `Ctrl-y` / `Ctrl-e` | Scroll one line up / down |
| `[` / `]` | Scroll down / up one line; hold to repeat (no prefix in copy mode) |
| `z` | Scroll so the cursor is in the middle |
| `/` / `?` | Search forward / backward (a small "search" dialog, Enter runs it) |
| `s` | Flash jump, like `s` in nvim: the pane's text turns gray, type one or more characters, every match is highlighted and gets a label right after it; press a label to move the cursor there (Enter = the nearest match, Backspace edits, Esc cancels). A selection started with `v` is extended. Needs `python3` and `~/.tmux/flash.py` |
| `n` / `N` | Next / previous match |
| `*` / `#` | Search forward / backward for the word under the cursor |
| `f` `F` `t` `T` + a character | Jump to / before that character on the line (a small dialog that reads one key). `;` repeats, `,` repeats the other way |
| `X` / `Alt-x` | Set a mark / jump to it |
| `1`..`9` | Count prefix (for example `5j`) |
| `:` | Go to a line number |
| `r` | Refresh from the pane |

Pasting: stock `Alt-e ]` (paste the tmux buffer) is taken by consume-or-expel, so paste the system clipboard with the
terminal's own paste (`Ctrl-Shift-v` in Alacritty). `Alt-e =` lists the tmux buffers and pastes the one you pick, `Alt-e #` just lists them.

## Mouse

The mouse is on.

| Action | Does |
|---|---|
| Click a pane | Focus it |
| Click a window tab | Switch to that window |
| Wheel over a pane | Scroll up enters copy mode and leaves it by itself when you scroll back to the bottom (like a normal terminal), with the relative line numbers shown; `Alt-e v` is the sticky way in; over a full-screen app such as nvim the wheel is sent to the app |
| Wheel over the status bar | Previous / next window |
| Drag inside a pane | Does not start copy mode from a normal pane (use `Alt-e v`, or `Shift`+drag for the terminal's own selection). Inside copy mode it selects text; releasing copies it to tmux's buffer and keeps copy mode open (use `y` in copy mode to be sure it reaches the system clipboard) |
| Double-click / triple-click | In copy mode: select a word / a line and copy it (copy mode stays open). Does nothing in a normal pane |
| Drag a border | Resize the panes |
| Right-click a pane / a tab / the left of the status bar | Menus (pane actions, window actions, session actions) |

## Other

| Keys | Does |
|---|---|
| `R` | Reload `~/.tmux.conf` (was `r`; `r` is the resize mode now) |
| `r` | Resize mode, like i3: `h` `j` `k` `l` resize the active pane in 10% steps, `=` equal sizes, `Esc` / `Enter` / `q` leave (any other key leaves too). The status label shows RESIZE while it is on |
| `:` | tmux command line in a popup: the commands are listed as you type (with their options), `Tab` completes the highlighted one, `Enter` runs what is typed |
| `?` | List every key binding (searchable) |
| `T` | Set the pane title (a small dialog, prefilled with the current title) |
| `t` | Clock (any key leaves) |
| `~` | Show the last messages |

| `Ctrl-z` | Suspend the tmux client |
| `Alt-e` `Alt-e` | Send a literal `Alt-e` to the program in the pane |

## Status bar

Far left, on the darkest colour: the notification bell (see below). Then, on dark teal: the OS icon (Nerd Font, picked from
`/etc/os-release`) and the current user.
Then: the mode label. Grey `NORMAL`, dark purple `COMMAND` while a dialog is open (new window, rename, close, go to window, layout, search, goto line, jump...), yellow `PREFIX` while the prefix is pressed,
blue `COPY` in copy mode, lilac `ZOOM` when a pane is zoomed (same idea as the nvim mode
colours). Next to it, joined: `pane/total` and what the current pane is running
(`nvim`, `zsh`, ...).
Right side: the window tabs (the current one as a darker block, `Z` marks a zoomed
window), then date + time, and on the far right `Session <name>` with an icon on
the same dark teal as the user. The key hints are in the `Alt-e` dropdown, not in
the status bar.

Colours are the koda-glade ones from the nvim lualine (see the comment above
the statusline in `tmux.conf`).

## Keys that changed from stock tmux

| Key | Stock | Here |
|---|---|---|
| prefix | `Ctrl-b` | `Alt-e` (opens the key dropdown) |
| `d` | detach | session picker (the `stacked` preset is now `a` then `2`; detach is `Q`) |
| `a` | (unused) | opens the layout dialog: `1` = `side` preset (3 terminals, 65 / 35), `2` = `stacked` |
| `C` | customize mode | fill the row |
| `o` | next pane | previous window |
| `p` | previous window | next window |
| `n` | next window | (unused; `p` is next window, the top focus mode is `m` then `2`) |
| `N` | (unused) | new window |
| `c` | new window | grow the pane to fill its column |
| `[` / `]` | copy mode / paste | consume / expel panes (copy mode is `v`) |
| `\` / `-` | (unused) / (unused) | split side by side / stacked |
| `←` `↓` `↑` `→` | focus | move the pane (focus is `h` `j` `k` `l`) |
| `H` `J` `K` `L` | (unused) | resize |
| `Space` | cycle layouts | unbound |
| `b` | (unused) | box on / off |
| `m` | (unused; `M` clears the marked pane) | focus mode (`1` left, `2` top) |

### Compact prompts

Nothing asks you on the status line any more: every prompt is a small dialog, and while it is open the mode label reads `COMMAND` in dark purple. In copy mode `/` `?` (search), `:` (goto line), `f` `F` `t` `T` (jump to a character) and the count prefix `1`..`9` (digits, then the key to repeat) open dialogs too. `Alt-e /` (describe key) is unbound.

Rename (`Alt-e ,` / `$`), close (`x` / `D` / `&` / `X`), command (`:`), and window jump/move/search (`'` / `.` / `f`) use the same rounded, three-row popup as the new-window dialog. Rename/input accepts Enter and cancels with Esc or Ctrl-C. Close accepts only `y` or `Y`; any other key cancels. `Q` still detaches without closing programs.
