#!/bin/bash
# Cygnus-Ubuntu: Solitude login screen
#
# Replaces GDM with SDDM running hypr-setup's Solitude greeter theme
# (dotfiles/sddm/solitude), so the login screen matches the lock screen, the
# bar and the rest of the desktop.
#
#   sudo ./scripts/install-sddm.sh           install SDDM + theme, switch to it
#   sudo ./scripts/install-sddm.sh --x11     same, but keep the greeter on X11
#   sudo ./scripts/install-sddm.sh --revert  switch back to GDM
#
# Nothing is stopped or restarted: the switch takes effect on the next boot,
# so the session this runs from is never pulled out from under you. GDM stays
# installed, which is what makes --revert a one-liner.
#
# Preview the greeter without logging out:
#   sddm-greeter-qt6 --test-mode --theme /usr/share/sddm/themes/solitude

set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

print_success() { echo -e "${GREEN}✓ $1${NC}"; }
print_error() { echo -e "${RED}✗ $1${NC}"; }
print_warning() { echo -e "${YELLOW}! $1${NC}"; }
print_info() { echo -e "${BLUE}→ $1${NC}"; }

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
THEME_SRC="$REPO_ROOT/dotfiles/sddm/solitude"
THEME_DEST="/usr/share/sddm/themes/solitude"
BG="$REPO_ROOT/wallpapers/2-wreakage.jpg"
STATE="/var/lib/sddm/state.conf"
# The plain session, not hyprland-uwsm.desktop: uwsm is not installed on
# Ubuntu, and a greeter that remembers that entry would fail every login.
SESSION="/usr/share/wayland-sessions/hyprland.desktop"

MODE="install"
WAYLAND=1
for arg in "$@"; do
    case "$arg" in
        --revert) MODE="revert" ;;
        --x11)    WAYLAND=0 ;;
        -h|--help) sed -n '2,17p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) print_error "unknown option: $arg"; exit 2 ;;
    esac
done

if [[ $EUID -ne 0 ]]; then
    print_error "needs root — run: sudo $0 $*"
    exit 1
fi

# Pick the display manager the way Ubuntu does it, so dpkg and the
# display-manager.service alias agree about which one starts on boot.
set_display_manager() {
    local dm="$1" bin="$2"
    echo "$dm shared/default-x-display-manager select $dm" | debconf-set-selections
    echo "$bin" > /etc/X11/default-display-manager
    DEBIAN_FRONTEND=noninteractive dpkg-reconfigure "$dm" >/dev/null 2>&1 || true
    systemctl enable --force "$dm.service" >/dev/null
}

if [[ "$MODE" == "revert" ]]; then
    print_info "Switching the login screen back to GDM..."
    set_display_manager gdm3 /usr/sbin/gdm3
    print_success "GDM starts on the next boot (SDDM and the theme are left installed)"
    exit 0
fi

[[ -d "$THEME_SRC" ]] || { print_error "theme missing: $THEME_SRC"; exit 1; }
[[ -f "$BG" ]] || { print_error "background missing: $BG"; exit 1; }

# ----------------------------------------------------------------- packages
print_info "Installing SDDM..."
# Preseeding the choice keeps apt from stopping on the "which display
# manager?" dialog; the actual switch is done explicitly further down.
echo "sddm shared/default-x-display-manager select sddm" | debconf-set-selections
# A third-party repo with an expired key makes `apt-get update` exit non-zero
# even though Ubuntu's own indexes refreshed fine. That is not this script's
# problem to fix, so it warns and carries on; the install below still fails
# loudly if the packages really cannot be fetched.
if ! apt-get update -qq; then
    print_warning "apt-get update reported errors (see above) — continuing with the indexes it did fetch"
fi
# qtquick-effects: MultiEffect draws the wallpaper blur and the frosted card.
DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends \
    sddm qml6-module-qtquick-effects qml6-module-qtquick-layouts
if [[ $WAYLAND -eq 1 ]]; then
    DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends weston
fi
print_success "sddm $(dpkg-query -W -f='${Version}' sddm)"

# -------------------------------------------------------------------- theme
print_info "Installing the Solitude greeter theme..."
rm -rf "$THEME_DEST"
install -dm755 "$THEME_DEST"
install -m644 "$THEME_SRC/Main.qml" "$THEME_SRC/LoginSurface.qml" \
    "$THEME_SRC/metadata.desktop" "$THEME_DEST/"
install -m644 "$BG" "$THEME_DEST/background.jpg"

# theme.conf is written rather than copied, so the fallback account is baked in
# here and no username is ever committed to the repo. The greeter draws no user
# list; on a machine SDDM has never seen a login on, this is who it logs in.
GREETER_USER="${SUDO_USER:-}"
sed "s|^defaultUser=.*|defaultUser=$GREETER_USER|" "$THEME_SRC/theme.conf" > "$THEME_DEST/theme.conf"
chmod 644 "$THEME_DEST/theme.conf"

# metadata.desktop asks for QtVersion=6, which SDDM turns into the path
# /usr/bin/sddm-greeter-qt6. Ubuntu's SDDM is a Qt6-only build; if it names
# the binary plain sddm-greeter, that key would send SDDM looking for a file
# that does not exist and it would fall back to its embedded theme.
if [[ ! -x /usr/bin/sddm-greeter-qt6 ]]; then
    if ldd /usr/bin/sddm-greeter 2>/dev/null | grep -q 'libQt6Core'; then
        sed -i '/^QtVersion=/d' "$THEME_DEST/metadata.desktop"
        print_info "sddm-greeter is the Qt6 build; dropped QtVersion from metadata.desktop"
    else
        print_warning "no Qt6 greeter found — the theme will fall back to SDDM's embedded one"
    fi
fi
print_success "$THEME_DEST"

# ------------------------------------------------------------------- config
install -dm755 /etc/sddm.conf.d
cat > /etc/sddm.conf.d/10-solitude.conf <<'CONF'
[Theme]
Current=solitude
CONF
print_success "/etc/sddm.conf.d/10-solitude.conf"

# SDDM defaults to DisplayServer=x11, and that greeter's Xorg stays alive on
# its VT for the whole session, holding the GPU alongside Hyprland. A Wayland
# greeter under weston's kiosk shell avoids that. The theme is QML either way.
if [[ $WAYLAND -eq 1 ]] && command -v weston >/dev/null; then
    cat > /etc/sddm.conf.d/10-wayland.conf <<'CONF'
[General]
DisplayServer=wayland

[Wayland]
CompositorCommand=weston --shell=kiosk
EnableHiDPI=true
CONF
    print_success "/etc/sddm.conf.d/10-wayland.conf (greeter on Wayland)"
else
    rm -f /etc/sddm.conf.d/10-wayland.conf
    print_info "greeter stays on X11"
fi

# -------------------------------------------------------- remembered session
# The theme has no session picker: it logs in to whatever SDDM remembers. On a
# fresh SDDM that is nothing, and the first entry sorts as hyprland-uwsm —
# so seed Hyprland, and correct a remembered uwsm entry.
if [[ -f "$SESSION" ]]; then
    install -d -o sddm -g sddm -m 750 /var/lib/sddm
    if [[ ! -f "$STATE" ]] || ! grep -q "^Session=$SESSION$" "$STATE"; then
        {
            echo "[Last]"
            [[ -n "$GREETER_USER" ]] && echo "User=$GREETER_USER"
            echo "Session=$SESSION"
        } > "$STATE"
        chown sddm:sddm "$STATE"
        print_success "remembered session: $(basename "$SESSION")"
    fi
else
    print_warning "$SESSION not found — the greeter will log in to whatever session sorts first"
fi

# ------------------------------------------------------------------- switch
print_info "Making SDDM the display manager..."
set_display_manager sddm /usr/bin/sddm
print_success "SDDM starts on the next boot"

echo
print_info "Preview without logging out:"
if [[ -x /usr/bin/sddm-greeter-qt6 ]]; then
    echo "  sddm-greeter-qt6 --test-mode --theme $THEME_DEST"
else
    echo "  sddm-greeter --test-mode --theme $THEME_DEST"
fi
print_info "Back to GDM at any time:  sudo $0 --revert"
