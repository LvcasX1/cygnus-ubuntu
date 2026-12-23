#!/bin/bash
# Pop window out: if tiled, make floating and resize to 80% centered
# If already floating, return to tiled (size restores automatically)

is_floating=$(hyprctl activewindow -j | jq -r '.floating')

if [[ "$is_floating" == "true" ]]; then
    # Return to tiled
    hyprctl dispatch 'hl.dsp.window.float({ action = "toggle" })'
else
    # Make floating, resize to 80% of the monitor's logical size, and center
    hyprctl eval '
        local m = hl.get_active_monitor()
        hl.dispatch(hl.dsp.window.float({ action = "toggle" }))
        hl.dispatch(hl.dsp.window.resize({ x = math.floor(m.width / m.scale * 0.8), y = math.floor(m.height / m.scale * 0.8) }))
        hl.dispatch(hl.dsp.window.center())
    '
fi
