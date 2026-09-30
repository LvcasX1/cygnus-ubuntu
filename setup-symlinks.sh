#!/bin/bash
# Cygnus-Ubuntu: Dotfiles Symlink Setup
# Part of Cygnus-Ubuntu Installer
#
# Creates symlinks from the repo dotfiles to their expected locations

set -e

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'
BOLD='\033[1m'

print_success() { echo -e "${GREEN}✓ $1${NC}"; }
print_error() { echo -e "${RED}✗ $1${NC}"; }
print_warning() { echo -e "${YELLOW}! $1${NC}"; }
print_info() { echo -e "${BLUE}→ $1${NC}"; }

# Script directory (repo root)
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOTFILES_DIR="$SCRIPT_DIR/dotfiles"
BACKUP_DIR="$HOME/.config/cygnus-ubuntu-backups/$(date +%Y%m%d_%H%M%S)"

# Create backup directory
mkdir -p "$BACKUP_DIR"

# Backup and remove existing file/directory
backup_existing() {
    local target=$1
    local name=$(basename "$target")

    if [[ -e "$target" ]] && [[ ! -L "$target" ]]; then
        print_warning "Backing up existing $name to $BACKUP_DIR/"
        mv "$target" "$BACKUP_DIR/"
    elif [[ -L "$target" ]]; then
        # Remove existing symlink
        rm "$target"
    fi
}

# Create symlink
create_symlink() {
    local source=$1
    local target=$2
    local name=$(basename "$target")

    if [[ ! -e "$source" ]]; then
        print_warning "Source not found: $source"
        return 1
    fi

    # Ensure parent directory exists
    mkdir -p "$(dirname "$target")"

    # Backup existing
    backup_existing "$target"

    # Create symlink
    ln -sf "$source" "$target"
    print_success "Linked $name → $source"
}

echo ""
echo -e "${CYAN}${BOLD}═══════════════════════════════════════════════════════════${NC}"
echo -e "${CYAN}${BOLD}  Cygnus-Ubuntu Dotfiles Symlink Setup${NC}"
echo -e "${CYAN}${BOLD}═══════════════════════════════════════════════════════════${NC}"
echo ""

# Check if dotfiles directory exists
if [[ ! -d "$DOTFILES_DIR" ]]; then
    print_error "Dotfiles directory not found: $DOTFILES_DIR"
    print_info "Please run the installer first to set up the dotfiles directory."
    exit 1
fi

print_info "Source: $DOTFILES_DIR"
print_info "Backups will be saved to: $BACKUP_DIR"
echo ""

# Hyprland configuration
if [[ -d "$DOTFILES_DIR/hypr" ]]; then
    print_info "Setting up Hyprland configuration..."
    create_symlink "$DOTFILES_DIR/hypr" "$HOME/.config/hypr"
fi

# tmux (Solitude via the terminal's ANSI palette)
if [[ -f "$DOTFILES_DIR/tmux/tmux.conf" ]]; then
    print_info "Setting up tmux configuration..."
    create_symlink "$DOTFILES_DIR/tmux/tmux.conf" "$HOME/.config/tmux/tmux.conf"
fi

# yazi. theme.toml needs the tmTheme's ABSOLUTE path (yazi does not expand ~),
# so it is written from theme.toml.in rather than linked.
if [[ -d "$DOTFILES_DIR/yazi" ]]; then
    print_info "Setting up yazi configuration..."
    create_symlink "$DOTFILES_DIR/yazi/yazi.toml" "$HOME/.config/yazi/yazi.toml"
    create_symlink "$DOTFILES_DIR/yazi/Solitude.tmTheme" "$HOME/.config/yazi/Solitude.tmTheme"
    backup_existing "$HOME/.config/yazi/theme.toml"
    sed "s|@HOME@|$HOME|g" "$DOTFILES_DIR/yazi/theme.toml.in" > "$HOME/.config/yazi/theme.toml"
    print_success "Rendered theme.toml"
fi

# Quickshell (bar, launcher, OSD, panels). Linked file by file, not as a
# directory: wallust writes qml_color.json into ~/.config/quickshell, and a
# directory link would send that generated file into the repo.
if [[ -d "$DOTFILES_DIR/quickshell" ]]; then
    print_info "Setting up Quickshell configuration..."
    if [[ -L "$HOME/.config/quickshell" ]]; then
        rm "$HOME/.config/quickshell"
    fi
    for f in "$DOTFILES_DIR"/quickshell/*; do
        create_symlink "$f" "$HOME/.config/quickshell/$(basename "$f")"
    done
fi

# Waybar configuration
if [[ -d "$DOTFILES_DIR/waybar" ]]; then
    print_info "Setting up Waybar configuration..."
    create_symlink "$DOTFILES_DIR/waybar" "$HOME/.config/waybar"
fi

# Rofi configuration
if [[ -d "$DOTFILES_DIR/rofi" ]]; then
    print_info "Setting up Rofi configuration..."
    create_symlink "$DOTFILES_DIR/rofi" "$HOME/.config/rofi"
fi

# Neovim configuration
if [[ -d "$DOTFILES_DIR/nvim" ]]; then
    print_info "Setting up Neovim configuration..."
    create_symlink "$DOTFILES_DIR/nvim" "$HOME/.config/nvim"
fi

# SwayNC configuration
if [[ -d "$DOTFILES_DIR/swaync" ]]; then
    print_info "Setting up SwayNC configuration..."
    create_symlink "$DOTFILES_DIR/swaync" "$HOME/.config/swaync"
fi

# Ghostty configuration
if [[ -d "$DOTFILES_DIR/ghostty" ]]; then
    print_info "Setting up Ghostty configuration..."
    create_symlink "$DOTFILES_DIR/ghostty" "$HOME/.config/ghostty"
fi

# WezTerm configuration
if [[ -d "$DOTFILES_DIR/wezterm" ]]; then
    print_info "Setting up WezTerm configuration..."
    create_symlink "$DOTFILES_DIR/wezterm" "$HOME/.config/wezterm"
fi

# Kitty configuration
if [[ -d "$DOTFILES_DIR/kitty" ]]; then
    print_info "Setting up Kitty configuration..."
    create_symlink "$DOTFILES_DIR/kitty" "$HOME/.config/kitty"
fi

# Zsh configuration
if [[ -f "$DOTFILES_DIR/zshrc" ]]; then
    print_info "Setting up Zsh configuration..."
    create_symlink "$DOTFILES_DIR/zshrc" "$HOME/.zshrc"
fi

# Powerlevel10k prompt, in the Solitude palette
if [[ -f "$DOTFILES_DIR/p10k.zsh" ]]; then
    print_info "Setting up Powerlevel10k configuration..."
    create_symlink "$DOTFILES_DIR/p10k.zsh" "$HOME/.p10k.zsh"
fi

# Personal scripts (~/.local/bin), linked one by one
if [[ -d "$DOTFILES_DIR/bin" ]]; then
    print_info "Setting up ~/.local/bin scripts..."
    for f in "$DOTFILES_DIR"/bin/*; do
        create_symlink "$f" "$HOME/.local/bin/$(basename "$f")"
    done
fi

# Starship configuration
if [[ -f "$DOTFILES_DIR/starship.toml" ]]; then
    print_info "Setting up Starship configuration..."
    create_symlink "$DOTFILES_DIR/starship.toml" "$HOME/.config/starship.toml"
fi

# Cava configuration
if [[ -d "$DOTFILES_DIR/cava" ]]; then
    print_info "Setting up Cava configuration..."
    create_symlink "$DOTFILES_DIR/cava" "$HOME/.config/cava"
fi

# Btop configuration
if [[ -d "$DOTFILES_DIR/btop" ]]; then
    print_info "Setting up Btop configuration..."
    create_symlink "$DOTFILES_DIR/btop" "$HOME/.config/btop"
fi

# Fastfetch configuration
if [[ -d "$DOTFILES_DIR/fastfetch" ]]; then
    print_info "Setting up Fastfetch configuration..."
    create_symlink "$DOTFILES_DIR/fastfetch" "$HOME/.config/fastfetch"
fi

# GTK themes and settings
if [[ -d "$DOTFILES_DIR/gtk-3.0" ]]; then
    print_info "Setting up GTK-3.0 configuration..."
    create_symlink "$DOTFILES_DIR/gtk-3.0" "$HOME/.config/gtk-3.0"
fi

if [[ -d "$DOTFILES_DIR/gtk-4.0" ]]; then
    print_info "Setting up GTK-4.0 configuration..."
    create_symlink "$DOTFILES_DIR/gtk-4.0" "$HOME/.config/gtk-4.0"
fi

# Qt5ct configuration
if [[ -d "$DOTFILES_DIR/qt5ct" ]]; then
    print_info "Setting up Qt5ct configuration..."
    create_symlink "$DOTFILES_DIR/qt5ct" "$HOME/.config/qt5ct"
fi

# Qt6ct configuration
if [[ -d "$DOTFILES_DIR/qt6ct" ]]; then
    print_info "Setting up Qt6ct configuration..."
    create_symlink "$DOTFILES_DIR/qt6ct" "$HOME/.config/qt6ct"
fi

# Kvantum configuration
if [[ -d "$DOTFILES_DIR/Kvantum" ]]; then
    print_info "Setting up Kvantum configuration..."
    create_symlink "$DOTFILES_DIR/Kvantum" "$HOME/.config/Kvantum"
fi

# Wallust configuration
if [[ -d "$DOTFILES_DIR/wallust" ]]; then
    print_info "Setting up Wallust configuration..."
    create_symlink "$DOTFILES_DIR/wallust" "$HOME/.config/wallust"
fi

# Wallpaper state. Lives in current/ (gitignored) so the symlinked configs never
# need rewriting: swww loads current/background at login, hyprlock.conf sources
# current/wallpaper.conf, and the quickshell wallpaper picker updates both.
CURRENT_DIR="$SCRIPT_DIR/current"
DEFAULT_WALLPAPER="$HOME/Pictures/wallpapers/1-on-pole.jpg"
mkdir -p "$CURRENT_DIR"
if [[ ! -e "$CURRENT_DIR/background" ]] && [[ -f "$DEFAULT_WALLPAPER" ]]; then
    ln -sfn "$DEFAULT_WALLPAPER" "$CURRENT_DIR/background"
    print_success "Wallpaper set to $(basename "$DEFAULT_WALLPAPER")"
fi
if [[ ! -f "$CURRENT_DIR/wallpaper.conf" ]]; then
    printf '$lock_wallpaper = %s\n' "$(readlink -f "$CURRENT_DIR/background" 2>/dev/null || echo "$DEFAULT_WALLPAPER")" \
        > "$CURRENT_DIR/wallpaper.conf"
    print_success "Created lock screen wallpaper state"
fi

echo ""
print_success "Symlink setup complete!"
echo ""

# Check if backup directory has files
if [[ "$(ls -A "$BACKUP_DIR" 2>/dev/null)" ]]; then
    print_info "Backed up files are in: $BACKUP_DIR"
else
    # Remove empty backup directory
    rmdir "$BACKUP_DIR" 2>/dev/null || true
fi

print_info ""
print_info "To reload Hyprland: hyprctl reload"
print_info "To restart the bar: pkill -x qs; qs -d"
