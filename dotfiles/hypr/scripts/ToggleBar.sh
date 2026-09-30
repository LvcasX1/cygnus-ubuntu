#!/bin/bash
# Toggle the quickshell bar (and with it the launcher, OSD and panels)

if pgrep -x quickshell > /dev/null || pgrep -x qs > /dev/null; then
    pkill -x quickshell
    pkill -x qs
else
    qs -d > /dev/null 2>&1
fi
