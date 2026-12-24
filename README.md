# Cygnus-Ubuntu

![Cygnus-Ubuntu Screenshot](screenshot.jpg)

A curated Hyprland desktop for Ubuntu, dressed in the **Solitude** aesthetic from
[hypr-setup](https://github.com/LvcasX1/hypr-setup): a near-monochrome slate
palette, flat matte windows, and a Quickshell island bar that also draws the
launcher, the OSD, the quick panels and the password prompt.

![Hyprland](https://img.shields.io/badge/Hyprland-0.56-slategray)
![Quickshell](https://img.shields.io/badge/Quickshell-0.3.1-slategray)
![Ubuntu](https://img.shields.io/badge/Ubuntu-26.04-slategray)
![License](https://img.shields.io/badge/License-MIT-slategray)

## Overview

Cygnus-Ubuntu is a personal dotfiles collection for a fast, keyboard-driven
workflow. The look is ported from hypr-setup (which targets Arch) and adapted
to Ubuntu; the functionality comes from several Hyprland/Ubuntu projects,
credited below.

Everything under `dotfiles/` is **symlinked** into place, so an edit in
`~/.config` is an edit to this repo.

## Sources & Credits

| Project | Author | Description |
|---------|--------|-------------|
| [hypr-setup](https://github.com/LvcasX1/hypr-setup) | LvcasX1 | Solitude theme: Hyprland look, Quickshell bar, greeter, prompt, terminal and editor themes |
| [Ubuntu-Hyprland](https://github.com/JaKooLit/Ubuntu-Hyprland) | JaKooLit | Hyprland installation scripts and dotfiles for Ubuntu |
| [Omakub](https://github.com/basecamp/omakub) | Basecamp (DHH) | Opinionated Ubuntu setup for web developers |
| [Omarchy](https://github.com/basecamp/omarchy) | Basecamp (DHH) | Arch variant of Omakub; origin of the bar's panel and menu designs |
| [asus-linux](https://gitlab.com/asus-linux) | Luke Jones | ASUS laptop Linux support (asusctl, supergfxctl) |

## What's Included

### Desktop
- **Hyprland** - Tiling Wayland compositor: 5/10 gaps, 2px 45° gradient borders, 6px rounding, no blur or shadow
- **Quickshell** - The Solitude island bar (`dotfiles/quickshell/shell.qml`):
  - Workspaces, clock, tray and status icons for VPN, Bluetooth, network, audio, brightness and power, each opening its own panel
  - **Launcher / search bar** for apps and every bar menu action
  - **Bar menu** with Setup (network, Bluetooth, audio, brightness, battery, VPN, wallpaper, lid) and System (lock, suspend, log out, restart, shut down)
  - **On-screen display** for volume, brightness and keyboard backlight
  - **Twingate VPN panel**: connect, disconnect, sign in, and list or authenticate resources
  - **Polkit agent**: every `pkexec` password prompt is drawn in the theme
  - **Wallpaper picker** (swww)
- **SwayNC** - Notifications and notification center, restyled to hypr-setup's dunst spec
- **Hyprlock** / **Hypridle** - Lock screen (Solitude) and idle daemon
- **SDDM** - Solitude login screen (optional, see [Login Screen](#login-screen))
- **Rofi** - Secondary menus: emoji, calculator, clipboard, Cygnus menu
- **swww** - Wallpaper daemon
- **Waybar**, **wlogout** - Legacy, still in the repo but no longer started or bound

### Terminal & Shell
- **Ghostty** - Default terminal, Solitude palette as ANSI slots 0-15
- **Kitty** - Drop-down terminal, same palette
- **WezTerm** - Alternative terminal
- **Zsh** + **Oh-My-Zsh** + **Powerlevel10k** - Prompt repainted in Solitude (`p10ktheme` re-applies it after `p10k configure`)
- **tmux** - hypr-setup's config, `C-Space` prefix, colours from the terminal palette
- **Yazi** - Terminal file manager, Solitude theme and code-preview colours

### Development
- **Neovim** - LazyVim, with the Solitude colorscheme and lualine theme
- **lazygit** - Terminal UI for git
- **mise** - Polyglot runtime manager

### Theming
- **Adwaita-dark** - GTK theme
- **Yaru-sage-dark** - Icon theme (ships with Ubuntu)
- **qt5ct / qt6ct** - Fusion style + Solitude palette for Qt apps
- **btop** - Solitude theme
- **JetBrains Mono Nerd Font** - Bar, terminals, menus and prompts
- **Wallust** - Colorscheme generation

### Utilities
- **btop**, **cava**, **fastfetch**, **swappy**, **cliphist**, **hyprpicker**, **playerctl**

### ASUS Laptop Support
- **asusctl** - ASUS laptop control (also drives the keyboard-backlight keys)
- **supergfxctl** - GPU switching
- **rogauracore** - Keyboard RGB control

## Solitude Palette

Near-monochrome by design: `urgent` is the only hue, and it appears only for
failures and criticals (a wrong password, a critical notification, a full disk).

| Role | Hex | Usage |
|------|-----|-------|
| background | `#101315` | Windows, bar islands, panels, prompts |
| foreground | `#cacccc` | Primary text, active border gradient end |
| accent | `#798186` | Active state, border gradient start, strokes |
| selection | `#343d41` | Hovered rows, slider troughs |
| muted | `#4b4e55` | Secondary text, placeholders |
| urgent | `#de6145` | Errors and criticals only |

The same values live in `looknfeel.conf`, the top of `shell.qml`,
`dotfiles/ghostty/config` (ANSI slots 0-15) and every theme file listed above.

## Installation

### Prerequisites

- Ubuntu (tested on 26.04 with Hyprland 0.56.2 and Quickshell 0.3.1)
- Internet connection
- sudo privileges

### Quick Install

```bash
git clone https://github.com/LvcasX1/cygnus-ubuntu.git ~/.config/cygnus-ubuntu
cd ~/.config/cygnus-ubuntu
./install.sh
```

### Installation Options

The installer provides a menu with the following options:

| Option | Description |
|--------|-------------|
| **1** | Install Everything (Full Setup) |
| **2** | Base System Packages |
| **3** | Hyprland + Wayland Ecosystem (includes Quickshell and its QML modules) |
| **4** | Shell (Zsh + Oh-My-Zsh + Powerlevel10k + plugins) |
| **5** | Neovim + LazyVim |
| **6** | ASUS Tools (asusctl, rogauracore) |
| **7** | NVIDIA Drivers |
| **8** | Applications |
| **9** | Claude Code CLI |
| **T** | GTK/Icon/Cursor Themes |
| **S** | Setup Symlinks Only |
| **W** | Setup Wallpapers |
| **D** | Restore dconf Settings |

### Symlinks Only

If the dependencies are already installed and you only want the dotfiles:

```bash
./setup-symlinks.sh
```

It moves anything already in place to `~/.config/cygnus-ubuntu-backups/<timestamp>/`
and then links the repo's copy in its place. Nothing is deleted. A few entries
are special:

- `~/.config/quickshell` and `~/.local/bin` are linked **file by file**, because
  other programs write there (wallust generates `qml_color.json`).
- `~/.config/yazi/theme.toml` is **rendered** from `theme.toml.in`, because yazi
  needs the tmTheme's absolute path and does not expand `~`.
- Wallpaper state lives in the gitignored `current/` directory:
  `current/background` (loaded by swww at login) and `current/wallpaper.conf`
  (sourced by hyprlock). Changing the wallpaper never dirties the repo.

## Login Screen

Replaces GDM with SDDM running hypr-setup's Solitude greeter: the wallpaper,
softly blurred, with a single password card. There is no user list or session
picker; it logs in the last user to the Hyprland session.

```bash
sudo ./scripts/install-sddm.sh           # install SDDM + theme, switch on next boot
sudo ./scripts/install-sddm.sh --x11     # same, greeter on X11 instead of weston
sudo ./scripts/install-sddm.sh --revert  # back to GDM
```

Nothing restarts while it runs; the new greeter appears after a reboot. Re-run
it after changing anything in `dotfiles/sddm/solitude/`. Preview without logging
out:

```bash
sddm-greeter-qt6 --test-mode --theme /usr/share/sddm/themes/solitude
```

The older Tokyo Night GDM scripts (`gdm_wallpaper.sh`, `gdm_tokyonight_theme.sh`
in `dotfiles/hypr/scripts/`) are kept but no longer maintained.

## Directory Structure

```
cygnus-ubuntu/
├── dotfiles/                 # Everything here is symlinked into place
│   ├── bin/                  # ~/.local/bin scripts (p10k-solitude-colors)
│   ├── btop/                 # System monitor + Solitude theme
│   ├── cava/                 # Audio visualizer
│   ├── dconf/                # GNOME/GTK settings backup
│   ├── fastfetch/            # System info
│   ├── ghostty/              # Default terminal (Solitude palette, tab bar CSS)
│   ├── gtk-3.0/              # GTK3 settings
│   ├── hypr/                 # Hyprland
│   │   ├── cygnus-ubuntu/    # Main config
│   │   │   ├── hyprland-cygnus-ubuntu.conf   # entry point
│   │   │   ├── bindings.conf                 # keybindings
│   │   │   └── looknfeel.conf                # Solitude look
│   │   ├── configs/          # Startup apps, window rules
│   │   ├── scripts/          # Helper scripts (osd.sh, ToggleBar.sh, ...)
│   │   ├── UserConfigs/      # Environment, user overrides
│   │   ├── UserScripts/      # User scripts
│   │   ├── hyprlock.conf     # Solitude lock screen
│   │   ├── hypridle.conf     # Idle daemon
│   │   └── monitors.conf     # Written by nwg-displays and the bar's Display panel
│   ├── kitty/                # Drop-down terminal
│   ├── nvim/                 # LazyVim + Solitude colorscheme
│   ├── p10k.zsh              # Powerlevel10k prompt
│   ├── qt5ct/ qt6ct/         # Qt style + Solitude palette
│   ├── quickshell/           # Bar, launcher, OSD, panels, polkit prompt
│   ├── rofi/                 # Secondary menus (cygnus-ubuntu-shared.rasi holds the colours)
│   ├── sddm/solitude/        # Login screen theme
│   ├── swaync/               # Notifications
│   ├── tmux/                 # tmux
│   ├── wallust/              # Colorscheme generator
│   ├── yazi/                 # File manager + theme
│   ├── Kvantum/ waybar/ wezterm/   # Legacy / alternative
│   └── zshrc                 # Shell
├── scripts/                  # Installation scripts
│   ├── install-hyprland.sh   # Hyprland, Quickshell, Wayland tools
│   ├── install-sddm.sh       # Solitude login screen (run with sudo)
│   ├── install-shell.sh      # Zsh, Oh-My-Zsh, Powerlevel10k
│   └── ...
├── wallpapers/               # Solitude and Tokyo Night wallpapers
├── current/                  # Wallpaper state (gitignored)
├── install.sh                # Main installer
├── setup-symlinks.sh         # Symlink setup
└── validate.sh               # Configuration validator
```

## Keybindings

Default modifier key: `SUPER`. The full list is in
`dotfiles/hypr/cygnus-ubuntu/bindings.conf`.

### Windows
| Keybinding | Action |
|------------|--------|
| `SUPER + W` | Close window |
| `SUPER + Q` | Quit app (all its windows) |
| `SUPER + T` | Toggle floating/tiling |
| `SUPER + F` | Fullscreen |
| `SUPER + CTRL + F` | Maximize (keep bar visible) |
| `SUPER + A` | Toggle split direction |
| `SUPER + O` | Pop window out |
| `ALT + H/J/K/L` or `SUPER` + arrows | Move focus left/down/up/right |
| `SUPER + H/L`, `SUPER + J/K` | Move focus left/right, cycle windows |
| `SUPER + -` / `SUPER + =` | Shrink / grow width |
| `SUPER + SHIFT + -` / `SUPER + SHIFT + =` | Shrink / grow height |
| `SUPER + Mouse drag` | Move (left) / resize (right) |
| `ALT + Tab` | Cycle windows |
| `SUPER + G` | Toggle group |
| `SUPER + CTRL + O` | Toggle window opacity |

### Workspaces
| Keybinding | Action |
|------------|--------|
| `SUPER + 1-0` | Switch to workspace 1-10 |
| `SUPER + SHIFT + 1-0` | Move window to workspace |
| `SUPER + SHIFT + ALT + 1-0` | Move window silently |
| `SUPER + Tab` / `SUPER + SHIFT + Tab` | Next / previous workspace |
| `SUPER + ALT + D/F` | Previous / next workspace (relative) |
| `SUPER + SHIFT + ALT + Left/Right` | Move workspace to monitor |
| `SUPER + S` | Toggle scratchpad |
| `SUPER + ALT + S` | Move window to scratchpad |

### Bar & Launcher
| Keybinding | Action |
|------------|--------|
| `SUPER + Space` / `SUPER + D` | Launcher / search bar (apps and menu actions) |
| `SUPER + Escape` | Bar menu (Setup, System) |
| `CTRL + ALT + P` | Power options (bar System menu) |
| `SUPER + CTRL + B` | Toggle bar |
| `SUPER + SHIFT + N` | Notification center |

Any panel can be bound or scripted over Quickshell's IPC, for example
`quickshell ipc call panel toggle twingate`, `quickshell ipc call wallpaper toggle`
or `quickshell ipc call menu run lock`.

### Applications
| Keybinding | Action |
|------------|--------|
| `SUPER + Return` | Terminal (Ghostty) |
| `SUPER + E` | File manager |
| `SUPER + B` | Browser |
| `SUPER + CTRL + Escape` | btop |
| `SUPER + ALT + Space` | Cygnus-Ubuntu menu (rofi) |
| `CTRL + ALT + L` | Lock screen |
| `SUPER + CTRL + SHIFT + Q` | Exit Hyprland |

### Utilities
| Keybinding | Action |
|------------|--------|
| `SUPER + /` | Keybinds help (JaKooLit's built-in list; predates these bindings) |
| `SUPER + ALT + E` | Emoji picker |
| `SUPER + ALT + C` | Calculator |
| `SUPER + CTRL + V` | Clipboard manager |
| `SUPER + CTRL + N` | Toggle nightlight |
| `SUPER + CTRL + I` | Toggle idle lock |
| `SUPER + ALT + G` | Toggle gaps |
| `SUPER + SHIFT + C` | Color picker |

### Screenshots
| Keybinding | Action |
|------------|--------|
| `Print` | Full screenshot |
| `SUPER + Print` | Area screenshot |
| `ALT + Print` | Active window |
| `SUPER + SHIFT + Print` | Screenshot + edit (Satty, or swappy if missing) |

### Media Keys
| Keybinding | Action |
|------------|--------|
| `XF86Audio*` | Volume and mute (`wpctl`, shown on the bar's OSD) |
| `XF86MonBrightness*` | Screen brightness (`osd.sh`, shown on the OSD) |
| `XF86KbdBrightness*` | Keyboard backlight (`osd.sh`, via asusctl on ASUS) |
| `XF86AudioPlay/Next/Prev` | Media playback |

## Customization

- `dotfiles/hypr/cygnus-ubuntu/looknfeel.conf` - Gaps, borders, rounding, animations
- `dotfiles/hypr/cygnus-ubuntu/bindings.conf` - Keybindings
- `dotfiles/quickshell/shell.qml` - Bar, panels and prompts; palette and geometry tokens at the top
- `dotfiles/hypr/UserConfigs/` - Environment variables and user overrides

### Wallpapers

Place images in `~/Pictures/wallpapers/`, then pick one from the bar menu
(**Setup → Wallpaper**), the launcher (type "wallpaper"), or
`quickshell ipc call wallpaper next|prev|toggle`. The choice is applied live with
swww and carried over to the lock screen and the next login.

## Troubleshooting

### Bar not showing
```bash
qs log                      # show quickshell errors
pkill -x qs; qs -d          # restart it
```

### Password prompts fail ("Not authorized")
The bar is the polkit agent; with it stopped, `pkexec` has nothing to ask the
password with. Restart the bar (`SUPER + CTRL + B`, or `qs -d`).

### Brightness keys do nothing
brightnessctl needs the `video` group:
```bash
sudo usermod -aG video "$USER"   # then log out and back in
```

### Login screen falls back to SDDM's default look, or stays black
```bash
journalctl -b -u sddm
sudo ./scripts/install-sddm.sh --x11      # if weston is the problem
sudo ./scripts/install-sddm.sh --revert   # back to GDM (Ctrl+Alt+F3 for a console)
```

### Hyprland config errors
```bash
hyprctl configerrors
```

### Reset to defaults
```bash
./setup-symlinks.sh   # backups are created automatically
./validate.sh
```

## Contributing

This is a personal configuration, but feel free to fork and adapt it to your needs.

## License

MIT License - See individual project licenses for components from other sources.

## Acknowledgments

Special thanks to:
- **JaKooLit** for the Ubuntu-Hyprland scripts and dotfiles
- **DHH and Basecamp** for Omakub and Omarchy
- **Luke Jones** for asus-linux tools
- The **Hyprland** and **Quickshell** communities
- All the developers of the tools and applications included in this setup
