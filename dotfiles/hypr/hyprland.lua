-- Cygnus-Ubuntu Hyprland configuration (Lua).
-- Based on https://github.com/basecamp/omarchy
--
-- Hyprland 0.56 deprecated the hyprlang .conf format and 0.57 removes it. When
-- this file exists Hyprland loads it instead of hyprland.conf. To roll back to
-- the old config, delete or rename this file and run `hyprctl reload full-reset`.
--
-- Each require() below loads a file relative to ~/.config/hypr, with dots for
-- directories: require("cygnus-ubuntu.bindings") loads cygnus-ubuntu/bindings.lua.

-- Startup apps (wallpaper, applets, clipboard, idle daemon, the quickshell bar)
require("configs.Startup_Apps")

-- Environment variables
require("UserConfigs.ENVariables")

-- Monitors and workspaces (machine-local)
require("monitors")
require("workspaces")

-- Input
hl.config({
    input = {
        kb_layout  = "us",
        kb_variant = "mac",
        kb_options = "caps:escape,lv3:lalt_switch",
        numlock_by_default = true,

        repeat_rate  = 50,
        repeat_delay = 300,

        follow_mouse = 1,
        sensitivity  = 0,

        touchpad = {
            natural_scroll       = true,
            scroll_factor        = 0.4,
            disable_while_typing = true,
            tap_to_click         = true,
        },
    },
})

-- Look and feel (Solitude theme)
require("cygnus-ubuntu.looknfeel")

-- Keybindings
require("cygnus-ubuntu.bindings")

-- Window and layer rules
require("configs.WindowRules")

-- Additional Cygnus-Ubuntu window rules

-- Floating windows
for _, class in ipairs({ "pavucontrol", "nm-connection-editor", "blueman-manager", "gnome-calculator", "file-roller" }) do
    hl.window_rule({ match = { class = "^(" .. class .. ")$" }, float = true })
end
for _, title in ipairs({ "Picture-in-Picture", "Open File", "Save File", "Confirm to replace files" }) do
    hl.window_rule({ match = { title = "^(" .. title .. ")$" }, float = true })
end

-- Picture-in-picture
hl.window_rule({ match = { title = "^(Picture-in-Picture)$" }, pin = true, keep_aspect_ratio = true })

-- Dialog windows
hl.window_rule({ match = { class = "^()$", title = "^()$" }, float = true, center = true })

-- Rofi
hl.window_rule({ match = { class = "^(Rofi)$" }, float = true, stay_focused = true })

-- Layer rules for rofi (blur effect)
hl.layer_rule({ match = { namespace = "rofi" }, blur = true, xray = true, dim_around = true })
