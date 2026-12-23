-- Cygnus-Ubuntu keybindings for Hyprland.
-- Based on https://github.com/basecamp/omarchy, adapted for Ubuntu/HyDE.
--
-- Flags: `locked` keeps a bind working while the screen is locked (old `l`),
-- `repeating` repeats it while the key is held (old `e`).

local mainMod     = "SUPER"
local scriptsDir  = "$HOME/.config/hypr/scripts"

-- The "mac" keyboard variant and lv3:lalt_switch turn both Alt keys into AltGr
-- (MOD5), so a plain ALT bind never fires with them. Every ALT bind is
-- registered for MOD5 as well; ALT stays for layouts with a regular Alt.
local function bind(keys, ...)
    hl.bind(keys, ...)
    local altgr, n = keys:gsub("%f[%w]ALT%f[%W]", "MOD5")
    if n > 0 then hl.bind(altgr, ...) end
end

local function mod(keys)
    return mainMod .. " + " .. keys
end

local function exec(cmd)
    return hl.dsp.exec_cmd(cmd)
end

local lockedRepeat = { locked = true, repeating = true }
local locked       = { locked = true }

-- ═══════════════════════════════════════════════════════════════
-- WINDOW MANAGEMENT
-- ═══════════════════════════════════════════════════════════════
-- Close window
bind(mod("W"),             hl.dsp.window.close())
bind("CTRL + ALT + Delete", hl.dsp.window.close())
-- Quit the focused app: SIGTERM to its process, which closes all its windows
bind(mod("Q"), exec(scriptsDir .. "/KillActiveProcess.sh"))

-- Toggle split direction (dwindle)
bind(mod("A"), hl.dsp.layout("togglesplit"))

-- Toggle floating/tiling
bind(mod("T"), hl.dsp.window.float({ action = "toggle" }))

-- Fullscreen; SUPER + CTRL + F maximizes without hiding the bar
bind(mod("F"),        hl.dsp.window.fullscreen({ mode = "fullscreen" }))
bind(mod("CTRL + F"), hl.dsp.window.fullscreen({ mode = "maximized" }))

-- Pop window out: float it at 80% and center it, or return it to tiled
bind(mod("O"), exec(scriptsDir .. "/PopWindow.sh"))

-- ═══════════════════════════════════════════════════════════════
-- FOCUS NAVIGATION
-- ═══════════════════════════════════════════════════════════════
bind(mod("left"),  hl.dsp.focus({ direction = "left" }))
bind(mod("right"), hl.dsp.focus({ direction = "right" }))
bind(mod("up"),    hl.dsp.focus({ direction = "up" }))
bind(mod("down"),  hl.dsp.focus({ direction = "down" }))

-- Vim-style focus. J and K cycle through windows instead of moving focus
-- down/up, so they behave the same in every layout. (This replaces
-- scripts/KeybindsLayoutInit.sh, which rebound them with `hyprctl keyword`
-- at startup; Lua configs do not accept `hyprctl keyword`.)
bind(mod("H"), hl.dsp.focus({ direction = "left" }))
bind(mod("J"), hl.dsp.window.cycle_next())
bind(mod("K"), hl.dsp.window.cycle_next({ next = false }))
bind(mod("L"), hl.dsp.focus({ direction = "right" }))

-- ALT + H/J/K/L: directional focus
bind("ALT + H", hl.dsp.focus({ direction = "left" }))
bind("ALT + J", hl.dsp.focus({ direction = "down" }))
bind("ALT + K", hl.dsp.focus({ direction = "up" }))
bind("ALT + L", hl.dsp.focus({ direction = "right" }))

-- Cycle windows (ALT + TAB style) and raise the new one
bind("ALT + Tab", function()
    hl.dispatch(hl.dsp.window.cycle_next())
    hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top" }))
end)

-- ═══════════════════════════════════════════════════════════════
-- WORKSPACE MANAGEMENT
-- ═══════════════════════════════════════════════════════════════
-- SUPER + [1-0]: switch workspace
-- SUPER + SHIFT + [1-0]: move window to workspace and follow it
-- SUPER + SHIFT + ALT + [1-0]: move window to workspace silently
for i = 1, 10 do
    local key = tostring(i % 10) -- workspace 10 sits on the 0 key
    bind(mod(key),               hl.dsp.focus({ workspace = i }))
    bind(mod("SHIFT + " .. key), hl.dsp.window.move({ workspace = i, follow = true }))
    bind(mod("SHIFT + ALT + " .. key), hl.dsp.window.move({ workspace = i, follow = false }))
end

-- Navigate workspaces on the current monitor with SUPER + TAB
bind(mod("Tab"),         hl.dsp.focus({ workspace = "m+1" }))
bind(mod("SHIFT + Tab"), hl.dsp.focus({ workspace = "m-1" }))

-- SUPER + CTRL + Tab goes to the previous workspace and also cycles the
-- active group forward. (The old config bound both actions to this key.)
bind(mod("CTRL + Tab"), function()
    hl.dispatch(hl.dsp.focus({ workspace = "previous" }))
    hl.dispatch(hl.dsp.group.next())
end)

-- Navigate workspaces with SUPER + ALT + D/F
bind(mod("ALT + D"), hl.dsp.focus({ workspace = "r-1" }))
bind(mod("ALT + F"), hl.dsp.focus({ workspace = "r+1" }))

-- Move the current workspace between monitors
bind(mod("SHIFT + ALT + left"),  hl.dsp.workspace.move({ monitor = "l" }))
bind(mod("SHIFT + ALT + right"), hl.dsp.workspace.move({ monitor = "r" }))

-- Focus next monitor
bind("ALT + SHIFT + N", hl.dsp.focus({ monitor = "+1" }))

-- ═══════════════════════════════════════════════════════════════
-- WINDOW RESIZING
-- ═══════════════════════════════════════════════════════════════
bind(mod("minus"),         hl.dsp.window.resize({ x = -50, y = 0,   relative = true }))
bind(mod("equal"),         hl.dsp.window.resize({ x = 50,  y = 0,   relative = true }))
bind(mod("SHIFT + minus"), hl.dsp.window.resize({ x = 0,   y = -50, relative = true }))
bind(mod("SHIFT + equal"), hl.dsp.window.resize({ x = 0,   y = 50,  relative = true }))

-- Mouse move/resize
bind(mod("mouse:272"), hl.dsp.window.drag(),   { mouse = true })
bind(mod("mouse:273"), hl.dsp.window.resize(), { mouse = true })

-- ═══════════════════════════════════════════════════════════════
-- SCRATCHPAD (Special Workspace)
-- ═══════════════════════════════════════════════════════════════
bind(mod("S"),       hl.dsp.workspace.toggle_special("magic"))
bind(mod("ALT + S"), hl.dsp.window.move({ workspace = "special:magic", follow = true }))

-- ═══════════════════════════════════════════════════════════════
-- WINDOW GROUPS
-- ═══════════════════════════════════════════════════════════════
bind(mod("G"),                hl.dsp.group.toggle())
bind(mod("ALT + U"),          hl.dsp.window.move({ out_of_group = true }))
bind(mod("CTRL + SHIFT + Tab"), hl.dsp.group.prev())
-- SUPER + CTRL + Tab (next in group) is bound under WORKSPACE MANAGEMENT.

-- ═══════════════════════════════════════════════════════════════
-- CLIPBOARD (Universal Copy/Paste)
-- ═══════════════════════════════════════════════════════════════
bind(mod("C"), exec("wtype -M ctrl c -m ctrl"))
bind(mod("V"), exec("wtype -M ctrl v -m ctrl"))
bind(mod("X"), exec("wl-copy && wl-paste --clear"))

-- ═══════════════════════════════════════════════════════════════
-- MEDIA CONTROLS
-- ═══════════════════════════════════════════════════════════════
-- Volume. The quickshell bar watches PipeWire and shows its own HUD, so these
-- call wpctl directly; -l 1 caps the raise at 100%.
bind("XF86AudioRaiseVolume", exec("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"), lockedRepeat)
bind("XF86AudioLowerVolume", exec("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),      lockedRepeat)
bind("XF86AudioMute",        exec("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"),     locked)
bind("XF86AudioMicMute",     exec("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"),   locked)

-- Screen brightness and keyboard backlight, through osd.sh, which sets the
-- value and then pushes it to the bar's HUD.
bind("XF86MonBrightnessUp",   exec(scriptsDir .. "/osd.sh brightness-up"),   lockedRepeat)
bind("XF86MonBrightnessDown", exec(scriptsDir .. "/osd.sh brightness-down"), lockedRepeat)
bind("XF86KbdBrightnessUp",   exec(scriptsDir .. "/osd.sh kbd-up"),          lockedRepeat)
bind("XF86KbdBrightnessDown", exec(scriptsDir .. "/osd.sh kbd-down"),        lockedRepeat)

-- Media playback
bind("XF86AudioPlay",  exec("playerctl play-pause"), locked)
bind("XF86AudioPause", exec("playerctl play-pause"), locked)
bind("XF86AudioNext",  exec("playerctl next"),       locked)
bind("XF86AudioPrev",  exec("playerctl previous"),   locked)
bind("XF86AudioStop",  exec("playerctl stop"),       locked)

-- ═══════════════════════════════════════════════════════════════
-- UTILITIES
-- ═══════════════════════════════════════════════════════════════
-- App launcher / search bar (quickshell). Also searches every bar menu action.
bind(mod("Space"), exec("quickshell ipc call launcher toggle"))
bind(mod("D"),     exec("quickshell ipc call launcher toggle"))
-- Quickshell bar menu (same as clicking the Ubuntu mark)
bind(mod("Escape"), exec("quickshell ipc call menu toggle"))
-- Cygnus-Ubuntu menu (rofi)
bind(mod("ALT + Space"), exec("bash $HOME/.config/hypr/scripts/CygnusUbuntuMenu.sh"))
-- Emoji picker
bind(mod("ALT + E"), exec("bash $HOME/.config/hypr/scripts/RofiEmoji.sh"))
-- Calculator
bind(mod("ALT + C"), exec("bash $HOME/.config/hypr/UserScripts/RofiCalc.sh"))
-- Keybinds help
bind(mod("slash"), exec("bash $HOME/.config/hypr/scripts/KeyHints.sh"))
-- Clipboard manager
bind(mod("CTRL + V"), exec("bash $HOME/.config/hypr/scripts/ClipManager.sh"))
-- Toggle bar (quickshell)
bind(mod("CTRL + B"), exec(scriptsDir .. "/ToggleBar.sh"))
-- Toggle idle lock
bind(mod("CTRL + I"), exec(scriptsDir .. '/ToggleIdleLock.sh 2>/dev/null || notify-send "Idle lock toggled"'))
-- Toggle nightlight
bind(mod("CTRL + N"), exec(scriptsDir .. '/Hyprsunset.sh toggle 2>/dev/null || notify-send "Nightlight toggled"'))

-- ═══════════════════════════════════════════════════════════════
-- SCREENSHOTS
-- ═══════════════════════════════════════════════════════════════
bind("Print",               exec(scriptsDir .. "/ScreenShot.sh --now"))
bind(mod("Print"),          exec(scriptsDir .. "/ScreenShot.sh --area"))
bind(mod("SHIFT + Print"),  exec(scriptsDir .. "/ScreenShot.sh --swappy"))
bind("ALT + Print",         exec(scriptsDir .. "/ScreenShot.sh --active"))
-- macOS-style (macshot.py), on SUPER CTRL SHIFT: 3 = full screen, 4 = area (Space = window), 5 = menu.
-- Add ALT (or hold Ctrl while selecting) to copy to the clipboard instead of saving.
bind(mod("CTRL + SHIFT + 3"),       exec(scriptsDir .. "/macshot.py full"))
bind(mod("CTRL + ALT + SHIFT + 3"), exec(scriptsDir .. "/macshot.py full --clip"))
bind(mod("CTRL + SHIFT + 4"),       exec(scriptsDir .. "/macshot.py area"))
bind(mod("CTRL + ALT + SHIFT + 4"), exec(scriptsDir .. "/macshot.py area --clip"))
bind(mod("CTRL + SHIFT + 5"),       exec(scriptsDir .. "/macshot.py menu"))
-- Color picker
bind(mod("SHIFT + C"), exec("hyprpicker -a"))

-- ═══════════════════════════════════════════════════════════════
-- APPLICATION LAUNCHERS
-- ═══════════════════════════════════════════════════════════════
bind(mod("Return"),      exec("ghostty"))
bind(mod("E"),           exec("nautilus || thunar || dolphin"))
bind(mod("B"),           exec("firefox || brave || chromium"))
bind(mod("CTRL + Escape"), exec("ghostty -e btop"))
-- Lock screen
bind("CTRL + ALT + L", exec(scriptsDir .. "/LockScreen.sh"))
-- Power menu (the bar's System page: lock, suspend, log out, restart, shut down)
bind("CTRL + ALT + P", exec("quickshell ipc call menu page system"))
-- Notification panel
bind(mod("SHIFT + N"), exec("swaync-client -t -sw"))

-- ═══════════════════════════════════════════════════════════════
-- GAPS CONTROL (Cygnus-Ubuntu style)
-- ═══════════════════════════════════════════════════════════════
-- Toggle gaps off and back to the defaults set in looknfeel.lua.
local gapsOn = true
bind(mod("ALT + G"), function()
    gapsOn = not gapsOn
    hl.config({
        general = {
            gaps_in  = gapsOn and 5 or 0,
            gaps_out = gapsOn and 10 or 0,
        },
    })
end)

-- Toggle window opacity
bind(mod("CTRL + O"), hl.dsp.window.set_prop({ prop = "opaque", value = "toggle" }))

-- Exit Hyprland (kept well away from SUPER + Q)
bind(mod("CTRL + SHIFT + Q"), hl.dsp.exit())
