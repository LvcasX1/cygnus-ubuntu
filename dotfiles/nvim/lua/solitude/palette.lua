-- Solitude's sixteen slots, plus the handful of fills an editor needs and a
-- terminal does not.
--
-- The named tokens on the left are the ones the desktop uses (bar, hyprlock,
-- dunst, SDDM); the ANSI slots are the same set the terminal carries, listed in
-- the theme README. Both are here because nvim needs to speak in tokens
-- ("selection", "urgent") while `g:terminal_color_*` needs the slots in order.
--
--   slot            hex       role
--   black      0    #101315   background
--   red        1    #565d60
--   green      2    #9fa5a9   strings
--   yellow     3    #d9dbdc   the brightest slot — keywords
--   blue       4    #798186   accent
--   magenta    5    #aeaeae   types
--   cyan       6    #707070
--   gray       7    #cacccc   foreground
--   darkgray   8    #4b4e55   muted
--   lightred   9    #de6145   urgent — the one warm colour, spent sparingly
--   lightgreen 10   #343d41   selection
--   lightyellow 11  #c9c2b4   the one warm-leaning neutral — literals
--   lightblue  12   #5d6367   comments
--   lightmagenta 13 #9a9a9a
--   lightcyan  14   #707070
--   white      15   #a5aeb4   bright_foreground — functions, cursors
--
-- Fourteen of the sixteen are the same slate at a different lightness, so
-- lightness is the signal here the way it is in yazi's listing: what carries
-- structure comes forward, what you are allowed to skip recedes, and hue is
-- spent exactly once, on the thing that is wrong.

local M = {}

M.colors = {
  -- surfaces
  bg          = "#101315", -- background
  bg_dark     = "#0c0e10", -- dark_background — floats, sidebars, statusline
  bg_darker   = "#080a0b", -- darker_background — behind everything else
  bg_line     = "#1a1f22", -- the tmTheme's lineHighlight
  sel         = "#343d41", -- selection
  border      = "#1e1e1e", -- Hyprland's inactive window edge

  -- the ramp, dim to bright
  muted       = "#4b4e55", -- 8  — line numbers, chrome you don't read
  slate       = "#565d60", -- 1
  dim         = "#5d6367", -- 12 — the dimmest thing that is still text
  mid         = "#707070", -- 6/14
  accent      = "#798186", -- 4  — operators, borders, connective tissue
  grey        = "#9a9a9a", -- 13
  soft        = "#9fa5a9", -- 2  — strings, just under plain text
  bright_fg   = "#a5aeb4", -- 15 — names you defined
  ash         = "#aeaeae", -- 5  — types: structure, but ambient
  warm        = "#c9c2b4", -- 11 — literals, the one warm-leaning neutral
  fg          = "#cacccc", -- 7  — plain text
  light_fg    = "#cbc2be",
  bright      = "#d9dbdc", -- 3  — keywords, the skeleton of a line
  urgent      = "#de6145", -- 9  — the only hue in the theme

  -- Two things the sixteen slots have no answer for, because a terminal never
  -- needs them: a rule dimmer than #1a1f22 but still visible, and fills to sit
  -- *under* text in a diff. Derived from the palette rather than picked — the
  -- guide sits between lineHighlight and selection, and the diff fills are the
  -- palette's two directions (slate for added, warm for removed) darkened until
  -- foreground still reads on top.
  guide       = "#242b2f",
  diff_add    = "#1b2427",
  diff_change = "#151d21",
  diff_text   = "#25333a",
  diff_delete = "#2c1b17",
}

-- The sixteen in slot order, for `g:terminal_color_*` and `:terminal`.
M.ansi = {
  "#101315", "#565d60", "#9fa5a9", "#d9dbdc",
  "#798186", "#aeaeae", "#707070", "#cacccc",
  "#4b4e55", "#de6145", "#343d41", "#c9c2b4",
  "#5d6367", "#9a9a9a", "#707070", "#a5aeb4",
}

return M
