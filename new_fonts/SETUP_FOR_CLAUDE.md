# Fonts: Iosevka Nerd Font everywhere (`new_fonts/`)

Set up on 2026-12-09. When the user asks to set up fonts on a machine, follow this. The user wanted to try it for a while: it is a bit
narrow (letters sit close together). Alternatives that are already installed as Nerd Fonts on the main machine: JetBrains Mono (the
previous DMS font), CaskaydiaCove (the previous GTK / Qt font), Fira Code, Roboto Mono. Cheap loosening for terminals: Alacritty
`[font] offset = { x = 1, y = 0 }` and a bigger size.

## 1. Install the font

Download `Iosevka.zip` from the nerd-fonts releases (github.com/ryanoasis/nerd-fonts, asset `Iosevka.zip`, 400 MB, 3 families x 27 styles,
no "Term" variant). Extract it into a new empty folder (it is downloaded data), then install only the styles that are used, for the two
families `IosevkaNerdFontMono` and `IosevkaNerdFont`: Regular, Italic, Medium, MediumItalic, SemiBold, SemiBoldItalic, Bold, BoldItalic.
That is 16 files, 225 MB, into `~/.local/share/fonts/Iosevka/`, then `fc-cache -f`. The family names are `Iosevka Nerd Font Mono`
(terminals, editors) and `Iosevka Nerd Font` (UI text). The Mono one has every glyph the tmux / nvim bars use (U+E0B0, F0F3, F2D0, F418,
F085, F0954, F111, 258A, 25CF); check that after installing.

## 2. System default: `new_fonts/fonts.conf` -> `~/.config/fontconfig/fonts.conf`

Maps `monospace` to Iosevka Nerd Font Mono and `sans-serif` to Iosevka Nerd Font, so everything that asks for the generic names (foot,
most native apps) follows. Check with `fc-match monospace` and `fc-match sans-serif`. Flatpak / Snap apps may not see
`~/.local/share/fonts`: they need `flatpak override --user --filesystem=~/.local/share/fonts:ro`.

## 3. Apps with their own setting (back each file up first)

| App | File / command | Value |
|---|---|---|
| Alacritty | `~/.config/alacritty/alacritty.toml`, a `[font]` table before `[window]` | normal / bold / italic / bold_italic `Iosevka Nerd Font Mono` (styles Regular, Bold, Italic, Bold Italic), `size = 12.0` ; window `padding = { x = 4, y = 1 }` with `dynamic_padding = true` (the leftover pixels are split evenly between top and bottom, left and right). A copy of the whole file is `new_fonts/alacritty.toml` (it imports `~/.config/alacritty/dank-theme.toml`, which DMS writes) |
| DMS | `~/.config/DankMaterialShell/settings.json` | `fontFamily` `Iosevka Nerd Font`, `monoFontFamily` `Iosevka Nerd Font Mono` |
| GTK 3 | `~/.config/gtk-3.0/settings.ini` | `gtk-font-name=Iosevka Nerd Font 11` |
| GTK 4 / libadwaita | `gsettings set org.gnome.desktop.interface` | `font-name 'Iosevka Nerd Font 11'`, `monospace-font-name 'Iosevka Nerd Font Mono 11'`, `document-font-name 'Iosevka Nerd Font 12'` |
| Qt 6 | `~/.config/qt6ct/qt6ct.conf` `[Fonts]` | `fixed="Iosevka Nerd Font Mono,11,-1,5,400,0,0,0,1,0,0,0,0,0,0,1"`, `general="Iosevka Nerd Font,11,-1,5,400,0,0,0,0,0,0,0,0,0,0,1"` |
| Qt 5 | `~/.config/qt5ct/qt5ct.conf` (add a `[Fonts]` section) | `fixed="Iosevka Nerd Font Mono,11,-1,5,50,0,0,0,0,0"`, `general="Iosevka Nerd Font,11,-1,5,50,0,0,0,0,0"` |
| qps | `~/.config/qps/qps.conf` `font=` | `Iosevka Nerd Font Mono,11,-1,5,50,0,0,0,0,0` |
| VS Code, VSCodium | `~/.config/Code/User/settings.json`, `~/.config/VSCodium/User/settings.json` | every `*fontFamily` key: `Iosevka Nerd Font` (the debug console one: `Iosevka Nerd Font Mono`). VSCodium had the unmatched name "Jetbrain Nerd Font" |
| Zed | `~/.config/zed/settings.json` | `ui_font_family` `Iosevka Nerd Font`; the terminal `font_family` and `buffer_font_family` `Iosevka Nerd Font Mono` |

tmux and nvim follow the terminal's font and need nothing. foot uses `monospace` (step 2). Restart the apps to see it.

## Limits

Apps and sites that ship their own web fonts ignore the system font: browsers (YouTube, GitHub), Electron apps (Mattermost, Slack,
Discord). Only a user stylesheet (the Stylus extension, per site) overrides them, and an `* { font-family }` rule breaks icon fonts.
Mattermost / Electron have no font setting. Code blocks that end their font list in plain `monospace` already follow step 2.

## Undo

Each edited file has a copy next to it, `*.bak-fontswitch-<timestamp>`. Delete `~/.config/fontconfig/fonts.conf` to put the system
defaults back. The old `gsettings` values were `font-name 'Adwaita Sans 11'`, `monospace-font-name 'Ubuntu Sans Mono 11'`,
`document-font-name 'Adwaita Sans 12'`. The old fonts: DMS JetBrainsMono Nerd Font / JetBrainsMono NF, GTK and Qt CaskaydiaCove Nerd Font Mono.
