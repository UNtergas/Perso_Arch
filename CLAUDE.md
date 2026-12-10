# Perso_Arch

## Reminder: nvim needs tree-sitter-cli on every machine

Since commit `cd81b544`, nvim-treesitter runs on its `main` branch, which needs `tree-sitter-cli` 0.26.1 or later. Without it, parsers can't be built, and TS/JS highlighting and folds stop working.

Before applying `new_vim/nvim/` on a machine, tell the user about this and check it:

1. Run `tree-sitter --version`. If it's missing or older than 0.26.1, run `cargo install tree-sitter-cli --locked`. Don't use npm (the plugin says not to), and apt may be too old (Ubuntu 26.04 has 0.25.9).
2. Check `nvim --version` is 0.12 or later.
3. Back up, then copy `new_vim/nvim/init.lua` and `lazy-lock.json` to `~/.config/nvim/`.
4. Run `nvim --headless '+Lazy! restore' +qa`. Parsers install on the next start.
5. Run `:checkhealth nvim-treesitter`. The `is not in runtimepath` error is a false alarm caused by a trailing slash in the check.
6. Check the language servers work, because a clean startup doesn't prove it. `nvim-lspconfig` must be at `d5c7e7bc` or later, and `~/.local/share/nvim/lazy/nvim-lspconfig/lsp/ts_ls.lua` must exist. Then open a real code file and run `:checkhealth vim.lsp`, or try `gd` and `gr`.

An older `lazy-lock.json` brings back a bug: `nvim-lspconfig` at `8a1529e4` (March 2025) has no `lsp/` folder, so no server starts, `gd` and `gr` do nothing, and Ctrl-click gives `E433: No tags file`. `lsp.log` shows `invalid "ts_ls" config ... cmd`. Always copy the lockfile from `new_vim/nvim/`, never from an older machine or backup.

`grug-far.nvim` (`SPC s r`) needs `ripgrep`. Trouble has been removed from nvim and kvim; do not reinstall it. Lspsaga provides references and diagnostic displays. Code actions use native LSP through the Snacks picker, not Lspsaga. `[d` / `]d` must jump without popups; use `SPC d` for diagnostic details.

Delete this section once every machine is done.

## kvim: the Kotlin Neovim (`new_kotlin_vim/`)

`kvim` is a second Neovim for Kotlin and Android work, run as `NVIM_APPNAME=kvim nvim` through the alias `alias kvim='NVIM_APPNAME=kvim nvim'` in `~/.zshrc`. It never touches the normal `nvim`.

When the user asks to set up `kvim` on a machine, or to work on its config, read `new_kotlin_vim/SETUP_FOR_CLAUDE.md` first. It has the install steps (including the alias), the checks, why each Kotlin customisation exists, and the rules for testing safely. The same `tree-sitter-cli` check as above applies. For the Android parts (binding classes, `gd` to a layout, the `SPC o p` layout preview) read `new_kotlin_vim/ANDROID_KOTLIN_NOTES.md`.

## tmux (`new_tmux/`)

When the user asks to set up tmux on a machine, or to work on its config, read `new_tmux/SETUP_FOR_CLAUDE.md` first. Require tmux 3.7+ (3.8 tested), upgrade older installations as documented there, and enable relative copy-mode line numbers by default. Check the running server version as well as the binary; never terminate existing sessions to upgrade. The config needs `~/.tmux/pane-col.sh`, `~/.tmux/flash.py` and `~/.tmux/copy-quote.sh` (copies of the scripts in `new_tmux/`, the last two need `python3`); `new_tmux/KEY_GUIDE.md` lists the keys.

## zsh (`new_zsh/`)

When the user asks to set up zsh or fzf on a machine, or to work on its config, read `new_zsh/SETUP_FOR_CLAUDE.md` first. `new_zsh/KEY_GUIDE.md` lists the keys.

## Fonts (`new_fonts/`)

When the user asks to set up fonts on a machine, or to change the font, read `new_fonts/SETUP_FOR_CLAUDE.md` first. The system uses Iosevka Nerd Font; it has the install steps, the fontconfig file (`new_fonts/fonts.conf`), the per-app settings and how to undo.
