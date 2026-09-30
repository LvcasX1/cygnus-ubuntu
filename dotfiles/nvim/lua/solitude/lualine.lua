-- Solitude for lualine.
--
-- lualine's `theme = "auto"` guesses a statusline from whatever the colorscheme
-- left in `Normal`/`StatusLine`, and for a near-monochrome palette the guess is
-- six shades of the same grey. So the modes are assigned by hand, on the same
-- reasoning yazi's `[mode]` block uses: lightness carries them, and the one that
-- can destroy what you have is the only one that gets hue.
--
--   normal   accent      the resting state, the colour the bar is
--   insert   brightest   you are changing the buffer
--   visual   #a5aeb4     yazi's `select_main`
--   replace  urgent      the one mode that overwrites — the same slot yazi
--                        gives `unset`, for the same reason
--   command  warm        a prompt, not an edit
--   terminal strings     someone else's process is on screen

local c = require("solitude.palette").colors

local b = { fg = c.accent, bg = c.sel }
local x = { fg = c.fg, bg = c.bg_dark }

return {
  normal   = { a = { fg = c.bg, bg = c.accent, gui = "bold" },    b = b, c = x },
  insert   = { a = { fg = c.bg, bg = c.bright, gui = "bold" },    b = b, c = x },
  visual   = { a = { fg = c.bg, bg = c.bright_fg, gui = "bold" }, b = b, c = x },
  replace  = { a = { fg = c.bg, bg = c.urgent, gui = "bold" },    b = b, c = x },
  command  = { a = { fg = c.bg, bg = c.warm, gui = "bold" },      b = b, c = x },
  terminal = { a = { fg = c.bg, bg = c.soft, gui = "bold" },      b = b, c = x },
  inactive = {
    a = { fg = c.muted, bg = c.bg_dark },
    b = { fg = c.muted, bg = c.bg_dark },
    c = { fg = c.muted, bg = c.bg_dark },
  },
}
