-- `:colorscheme solitude`. The config directory is always on the runtimepath,
-- so this resolves without the theme being a plugin — which it should not be:
-- it is one of this repo's files, like the tmTheme next to yazi's theme.toml.
require("solitude").load()
