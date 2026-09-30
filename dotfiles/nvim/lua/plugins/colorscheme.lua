-- Solitude is not a plugin: it lives in `lua/solitude/` and `colors/` in this
-- repo, the same way the yazi theme and the tmTheme do. Nothing to clone, so
-- all this file does is point LazyVim at it and hand lualine the matching
-- mode table, since lualine's `auto` cannot infer one from a monochrome ramp.
return {
  {
    "LazyVim/LazyVim",
    opts = {
      colorscheme = "solitude",
    },
  },

  {
    "nvim-lualine/lualine.nvim",
    opts = function(_, opts)
      opts.options = opts.options or {}
      opts.options.theme = require("solitude.lualine")
      return opts
    end,
  },
}
