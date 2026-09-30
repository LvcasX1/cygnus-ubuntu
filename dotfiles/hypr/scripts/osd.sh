#!/bin/sh
# Perform a brightness action, then tell the quickshell bar's HUD what the
# value became. Ported from hypr-setup's desktop/hypr/osd.sh.
#
# brightnessctl writes sysfs directly, which its udev rule allows for the
# `video` group only:  sudo usermod -aG video "$USER"  (then log in again).
#
# Volume is deliberately NOT handled here: the shell watches PipeWire directly,
# so it already catches wpctl, the bar's scroll wheel and the audio panel alike.
# Backlight has no such live source — sysfs attribute writes do not raise
# inotify events — hence this push.
set -eu

STEP_DISPLAY='5%'

# The keyboard backlight is found rather than named: asus::kbd_backlight here,
# spi::kbd_backlight on a MacBook, and so on. ASUS exposes 0-3, so small ranges
# step one level at a time and larger ones in tenths.
KBD=$(basename "$(ls -d /sys/class/leds/*kbd_backlight* 2>/dev/null | head -n1)" 2>/dev/null || true)
kbd_step() {
  max=$(brightnessctl -d "$KBD" -c leds m)
  [ "$max" -le 10 ] && echo 1 || echo $(( max / 10 ))
}

hud() { quickshell ipc call osd level "$1" "$2" "${3:-0}" >/dev/null 2>&1 || true; }

pct() {  # pct <current> <max>
  [ "$2" -gt 0 ] 2>/dev/null && echo $(( $1 * 100 / $2 )) || echo 0
}

case "${1:-}" in
  brightness-up)   brightnessctl set "+$STEP_DISPLAY" >/dev/null ;;
  brightness-down) brightnessctl set "$STEP_DISPLAY-" >/dev/null ;;
  # On ASUS the LED file is root-only; asusd owns it and asusctl asks it over
  # DBus, so no root and no video group is needed.
  kbd-up)          if command -v asusctl >/dev/null 2>&1; then asusctl -n >/dev/null
                   elif [ -n "$KBD" ]; then brightnessctl -d "$KBD" -c leds set "+$(kbd_step)" >/dev/null; fi ;;
  kbd-down)        if command -v asusctl >/dev/null 2>&1; then asusctl -p >/dev/null
                   elif [ -n "$KBD" ]; then brightnessctl -d "$KBD" -c leds set "$(kbd_step)-" >/dev/null; fi ;;
  *) echo "usage: $0 {brightness-up|brightness-down|kbd-up|kbd-down}" >&2; exit 2 ;;
esac

case "$1" in
  brightness-*) hud brightness "$(pct "$(brightnessctl g)" "$(brightnessctl m)")" ;;
  kbd-*)        [ -n "$KBD" ] && hud kbd "$(pct "$(brightnessctl -d "$KBD" -c leds g)" \
                                        "$(brightnessctl -d "$KBD" -c leds m)")" ;;
esac
