-- Commands and apps to run once, when Hyprland starts.
-- Each command runs through `sh -c`, so $HOME and shell operators work.

local scriptsDir  = "$HOME/.config/hypr/scripts"
local UserScripts = "$HOME/.config/hypr/UserScripts"
local wallDIR     = "$HOME/Pictures/wallpapers"
local SwwwRandom  = UserScripts .. "/WallpaperAutoChange.sh"

hl.on("hyprland.start", function()
    hl.exec_cmd("$HOME/.config/hypr/initial-boot.sh 2>/dev/null || true")

    -- Wallpaper
    hl.exec_cmd("swww-daemon --format xrgb && swww img $HOME/.config/cygnus-ubuntu/current/background --transition-type fade")
    -- Random wallpaper switcher, every 30 minutes:
    -- hl.exec_cmd(SwwwRandom .. " " .. wallDIR)

    hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP XDG_SESSION_TYPE")
    hl.exec_cmd("systemctl --user import-environment WAYLAND_DISPLAY XDG_CURRENT_DESKTOP XDG_SESSION_TYPE")

    -- Drop-down terminal. See https://github.com/JaKooLit/Hyprland-Dots/issues/810#issuecomment-3351947644
    hl.exec_cmd(scriptsDir .. "/Dropterminal.sh kitty &")

    -- Polkit agent: the quickshell bar registers itself (Quickshell.Services.Polkit)
    -- so password prompts match the theme. Only one agent can run per session.
    -- hl.exec_cmd(scriptsDir .. "/Polkit.sh")

    hl.exec_cmd("nm-applet --indicator")
    hl.exec_cmd("nm-tray") -- For Ubuntu
    hl.exec_cmd("swaync")

    -- Clipboard manager
    hl.exec_cmd("wl-paste --type text --watch cliphist store")
    hl.exec_cmd("wl-paste --type image --watch cliphist store")

    -- hypridle starts hyprlock
    hl.exec_cmd("hypridle")

    -- Resume Hyprsunset if its state was "on" in the previous session
    hl.exec_cmd(scriptsDir .. "/Hyprsunset.sh init")

    -- Bar, launcher, OSD and panels: the Solitude quickshell (~/.config/quickshell)
    hl.exec_cmd("qs")
end)
