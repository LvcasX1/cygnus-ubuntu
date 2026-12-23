-- Environment variables. See https://wiki.hypr.land/Configuring/Advanced-and-Cool/Environment-variables/

-- Current version of JaKooLit dotfiles
hl.env("DOTS_VERSION", "2.3.18")

-- Toolkit backends
hl.env("GDK_BACKEND", "wayland,x11,*")
hl.env("QT_QPA_PLATFORM", "wayland;xcb")
hl.env("CLUTTER_BACKEND", "wayland")
-- Run SDL2 applications on Wayland. Remove or set to x11 if games that ship
-- older SDL versions have compatibility issues.
-- hl.env("SDL_VIDEODRIVER", "wayland")

-- XDG
hl.env("XDG_CURRENT_DESKTOP", "Hyprland")
hl.env("XDG_SESSION_DESKTOP", "Hyprland")
hl.env("XDG_SESSION_TYPE", "wayland")
hl.env("XDG_DATA_DIRS", "/home/lvcas/.local/share/flatpak/exports/share:/var/lib/flatpak/exports/share:/usr/local/share:/usr/share:/var/lib/snapd/desktop")

-- Qt
hl.env("QT_AUTO_SCREEN_SCALE_FACTOR", "1")
hl.env("QT_WAYLAND_DISABLE_WINDOWDECORATION", "1")
hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")
-- hyprland-qt-support. Disabled: the package is not in Ubuntu's archive, and
-- naming a Qt Quick Controls style that is not installed makes every QML dialog
-- fail to load — polkit-kde's password prompt crashed on it, so pkexec (the bar's
-- Twingate and Tailscale panels) was always refused.
-- hl.env("QT_QUICK_CONTROLS_STYLE", "org.hyprland.style")

-- XWayland scale fix, useful with monitor scaling. Keep in step with monitors.lua
-- (1 is 100%, 1.5 is 150%). See https://wiki.hypr.land/Configuring/XWayland/
hl.env("GDK_SCALE", "1")
hl.env("QT_SCALE_FACTOR", "1")

-- Bibata-Modern-Ice cursor. Needs the hyprcursor version of the theme.
-- hl.env("HYPRCURSOR_THEME", "Bibata-Modern-Ice")
-- hl.env("HYPRCURSOR_SIZE", "24")

-- Firefox
hl.env("MOZ_ENABLE_WAYLAND", "1")

-- Electron > 28: auto selects Wayland if possible, X11 otherwise
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")

-- NVIDIA. See https://wiki.hypr.land/Nvidia/#environment-variables
hl.env("LIBVA_DRIVER_NAME", "nvidia")
hl.env("__GLX_VENDOR_LIBRARY_NAME", "nvidia")
hl.env("NVD_BACKEND", "direct")
hl.env("GSK_RENDERER", "ngl")
-- Additional NVIDIA variables. Enable with care.
-- hl.env("GBM_BACKEND", "nvidia-drm")
-- hl.env("__GL_GSYNC_ALLOWED", "1")         -- adaptive VSync
-- hl.env("__NV_PRIME_RENDER_OFFLOAD", "1")
-- hl.env("__VK_LAYER_NV_optimus", "NVIDIA_only")
-- hl.env("WLR_DRM_NO_ATOMIC", "1")

-- VMs and possibly NVIDIA: software Mesa rendering
-- hl.env("LIBGL_ALWAYS_SOFTWARE", "1")      -- may crash Hyprland
-- hl.env("WLR_RENDERER_ALLOW_SOFTWARE", "1")

-- NVIDIA Firefox hardware acceleration.
-- See https://github.com/elFarto/nvidia-vaapi-driver#configuration
-- hl.env("MOZ_DISABLE_RDD_SANDBOX", "1")
-- hl.env("EGL_PLATFORM", "wayland")

-- Aquamarine
-- hl.env("AQ_TRACE", "1")                   -- more verbose logging
-- HDMI hotplug fix: NVIDIA (card1) is primary because HDMI is wired through it,
-- and the AMD iGPU (card2) is secondary.
hl.env("AQ_DRM_DEVICES", "/dev/dri/card1:/dev/dri/card2")
-- hl.env("AQ_MGPU_NO_EXPLICIT", "1")        -- no explicit sync on mgpu buffers
-- hl.env("AQ_NO_MODIFIERS", "1")            -- no modifiers for DRM buffers

-- Hyprland
-- hl.env("HYPRLAND_TRACE", "1")             -- more verbose logging
-- hl.env("HYPRLAND_NO_RT", "1")             -- no realtime priority
-- hl.env("HYPRLAND_NO_SD_NOTIFY", "1")      -- no sd_notify calls under systemd
-- hl.env("HYPRLAND_NO_SD_VARS", "1")        -- no systemd/dbus activation env management
