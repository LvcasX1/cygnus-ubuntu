-- Cygnus-Ubuntu look and feel for Hyprland.
-- Theme: Solitude, ported from hypr-setup's desktop/hypr/solitude.lua.

-- Solitude palette.
-- The 45° gradient toward the foreground. The quickshell bar reuses this exact
-- pair as its island stroke, which is what makes bar and windows read as one set.
local activeBorder = { colors = { "rgba(798186ee)", "rgba(caccccee)" }, angle = 45 }
local inactive     = "rgb(1e1e1e)"
local fg           = "rgb(cacccc)"
local accent       = "rgb(798186)"

hl.config({
    general = {
        gaps_in     = 5,
        gaps_out    = 10,
        border_size = 2,

        col = {
            active_border   = activeBorder,
            inactive_border = inactive,
        },

        layout           = "dwindle",
        allow_tearing    = false,
        resize_on_border = false,
    },

    decoration = {
        rounding       = 6,
        rounding_power = 3,

        -- Flat and matte. Solitude's contrast is already low; blur and shadow
        -- muddy it and cost frames for nothing.
        blur   = { enabled = false },
        shadow = { enabled = false },
    },

    -- Groups (tabbed windows)
    group = {
        col = {
            border_active   = activeBorder,
            border_inactive = inactive,
        },

        groupbar = {
            enabled     = true,
            font_family = "JetBrainsMono Nerd Font",
            font_size   = 11,
            text_color  = fg,
            gradients   = false,
            height      = 20,

            col = {
                active   = accent,
                inactive = inactive,
            },
        },
    },

    animations = { enabled = true },

    dwindle = {
        preserve_split = true,
        force_split    = 2,
        smart_split    = false,
        smart_resizing = true,
    },

    master = {
        new_status = "master",
        mfact      = 0.55,
    },

    misc = {
        disable_hyprland_logo    = true,
        disable_splash_rendering = true,
        force_default_wallpaper  = 0,
        -- Fullscreen only: always-on VRR drops the refresh rate when the screen is
        -- idle, which makes the external HDMI monitor flicker.
        vrr                      = 2,
        mouse_move_enables_dpms  = true,
        key_press_enables_dpms   = true,
        enable_swallow           = true,
        swallow_regex            = "^(kitty|alacritty|foot|ghostty)$",
    },

    cursor = {
        hide_on_key_press = true,
        inactive_timeout  = 5,
    },

    xwayland = {
        force_zero_scaling = true,
    },
})

-- Opacity is a window rule, not decoration.active_opacity — that way an app
-- that needs to be fully opaque can drop the tag instead of fighting a global.
hl.window_rule({
    name  = "solitude-opacity-tag",
    match = { class = "^(.*)$" },
    tag   = "+solitude-opacity",
})

hl.window_rule({
    name    = "solitude-opacity",
    match   = { tag = "solitude-opacity" },
    opacity = "0.985 0.96",
})

-- Animations: quick, short, no bounce. easeOutQuint carries the weight.
hl.curve("easeOutQuint", { type = "bezier", points = { { 0.23, 1 },  { 0.32, 1 } } })
hl.curve("linear",       { type = "bezier", points = { { 0, 0 },     { 1, 1 } } })
hl.curve("almostLinear", { type = "bezier", points = { { 0.5, 0.5 }, { 0.75, 1 } } })
hl.curve("quick",        { type = "bezier", points = { { 0.15, 0 },  { 0.1, 1 } } })

hl.animation({ leaf = "border",           enabled = true,  speed = 5.39, bezier = "easeOutQuint" })
hl.animation({ leaf = "windows",          enabled = true,  speed = 3.79, bezier = "easeOutQuint" })
hl.animation({ leaf = "windowsIn",        enabled = true,  speed = 4.1,  bezier = "easeOutQuint", style = "popin 87%" })
hl.animation({ leaf = "windowsOut",       enabled = true,  speed = 1.49, bezier = "linear",       style = "popin 87%" })
hl.animation({ leaf = "fadeIn",           enabled = true,  speed = 1.73, bezier = "almostLinear" })
hl.animation({ leaf = "fadeOut",          enabled = true,  speed = 1.46, bezier = "almostLinear" })
hl.animation({ leaf = "fade",             enabled = true,  speed = 3.03, bezier = "quick" })
hl.animation({ leaf = "layers",           enabled = true,  speed = 3.81, bezier = "easeOutQuint" })
hl.animation({ leaf = "layersIn",         enabled = true,  speed = 4,    bezier = "easeOutQuint", style = "fade" })
hl.animation({ leaf = "layersOut",        enabled = true,  speed = 1.5,  bezier = "linear",       style = "fade" })
hl.animation({ leaf = "workspaces",       enabled = false })
hl.animation({ leaf = "specialWorkspace", enabled = true,  speed = 3,    bezier = "easeOutQuint", style = "slidevert" })
