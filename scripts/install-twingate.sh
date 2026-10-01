#!/bin/bash
# Cygnus-Ubuntu: Twingate without a password prompt
#
# Installs dotfiles/polkit/50-twingate.rules, which lets the bar's Twingate
# toggle start and stop twingate.service without asking for a password.
#
#   sudo ./scripts/install-twingate.sh           install the rule
#   sudo ./scripts/install-twingate.sh --revert  remove it
#
# polkitd picks up rules.d changes on its own; nothing needs restarting.

set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
NC='\033[0m'

print_success() { echo -e "${GREEN}✓ $1${NC}"; }
print_error() { echo -e "${RED}✗ $1${NC}"; }
print_info() { echo -e "${BLUE}→ $1${NC}"; }

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RULE_SRC="$REPO_ROOT/dotfiles/polkit/50-twingate.rules"
RULE_DEST="/etc/polkit-1/rules.d/50-twingate.rules"

MODE="install"
for arg in "$@"; do
    case "$arg" in
        --revert) MODE="revert" ;;
        -h|--help) sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) print_error "unknown option: $arg"; exit 2 ;;
    esac
done

if [[ $EUID -ne 0 ]]; then
    print_error "needs root — run: sudo $0 $*"
    exit 1
fi

if [[ "$MODE" == "revert" ]]; then
    rm -f "$RULE_DEST"
    print_success "Removed $RULE_DEST — Twingate asks for a password again"
    exit 0
fi

[[ -f "$RULE_SRC" ]] || { print_error "rule missing: $RULE_SRC"; exit 1; }

print_info "Installing polkit rule..."
install -m 644 -o root -g root "$RULE_SRC" "$RULE_DEST"
print_success "Twingate starts and stops without a password"
