#!/usr/bin/env bash
# /* ---- 💫 https://github.com/JaKooLit 💫 ---- */  ##

# Copied from Discord post. Thanks to @Zorg


# Read the pid from the JSON field. Grepping the plain output would also match
# a "pid: N" inside the window title, which any web page can set.
active_pid=$(hyprctl -j activewindow | jq -r '.pid // empty')

# Ask the process to quit (SIGTERM). With no focused window there is no pid.
[[ $active_pid =~ ^[1-9][0-9]*$ ]] && kill -- "$active_pid"
