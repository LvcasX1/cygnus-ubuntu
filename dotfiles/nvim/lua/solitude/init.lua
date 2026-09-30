-- Solitude for Neovim.
--
-- The same theme the bar, Alacritty, yazi and tmux run, written out as
-- highlight groups. It is a colorscheme in the same sense the tmTheme next to
-- yazi's theme.toml is one: nvim cannot be themed in ANSI slots the way tmux
-- and yazi are — floats, diffs and diagnostics need colours the sixteen slots
-- don't cover — so this file writes the ramp out in hex and keeps the
-- assignments identical to the tmTheme's.
--
-- Three rules carry the whole file:
--
--   1. Lightness is the signal. Keywords are the brightest thing in a buffer
--      because they are its skeleton; comments are the dimmest thing that is
--      still text because they are the part you are allowed to skip. Nothing
--      is told apart by hue, because there is no hue to tell it apart with.
--   2. `urgent` #de6145 appears only where something is unambiguously wrong —
--      an error, a deleted line, a broken thing. Not on jump labels, not on
--      "modified", not on the mode indicator. Once it starts meaning "look
--      here" it stops meaning "this is broken".
--   3. Dark ink on a light slab, never light text on a mid-slate fill. Every
--      selected/active chrome in the desktop is #101315 on the accent; that
--      is what PmenuSel, TabLineSel and the lualine mode block do here too.

local P = require("solitude.palette")

local M = {}

M.palette = P.colors

---@return table<string, vim.api.keyset.highlight>
function M.groups()
  local c = P.colors
  local none = "NONE"

  local g = {
    -- ------------------------------------------------------------------ editor
    Normal                 = { fg = c.fg, bg = c.bg },
    NormalNC               = { fg = c.fg, bg = c.bg },
    -- Floats sit one step *behind* the buffer, not in front of it. The desktop
    -- does the same with its panels: dark_background under the island fill.
    NormalFloat            = { fg = c.fg, bg = c.bg_dark },
    FloatBorder            = { fg = c.accent, bg = c.bg_dark },
    FloatTitle             = { fg = c.accent, bg = c.bg_dark, bold = true },
    NormalSB               = { fg = c.fg, bg = c.bg_dark },

    ColorColumn            = { bg = c.bg_dark },
    Conceal                = { fg = c.muted },
    Cursor                 = { fg = c.bg, bg = c.bright_fg },
    lCursor                = { fg = c.bg, bg = c.bright_fg },
    CursorIM               = { fg = c.bg, bg = c.bright_fg },
    CursorLine             = { bg = c.bg_line },
    CursorColumn           = { bg = c.bg_line },
    CursorLineNr           = { fg = c.fg, bold = true },
    CursorLineSign         = { bg = none },
    CursorLineFold         = { bg = none },
    LineNr                 = { fg = c.muted },
    LineNrAbove            = { fg = c.muted },
    LineNrBelow            = { fg = c.muted },
    SignColumn             = { fg = c.muted, bg = none },
    SignColumnSB           = { fg = c.muted, bg = c.bg_dark },
    FoldColumn             = { fg = c.muted, bg = none },
    Folded                 = { fg = c.dim, bg = c.bg_line },
    -- Directories brightest and bold, exactly as in yazi's listing.
    Directory              = { fg = c.bright, bold = true },
    EndOfBuffer            = { fg = c.bg },
    NonText                = { fg = c.muted },
    SpecialKey             = { fg = c.muted },
    Whitespace             = { fg = c.guide },
    MatchParen             = { fg = c.warm, bold = true },
    Title                  = { fg = c.accent, bold = true },
    VertSplit              = { fg = c.border },
    WinSeparator           = { fg = c.border },
    Visual                 = { bg = c.sel },
    VisualNOS              = { bg = c.sel },
    Substitute             = { fg = c.bg, bg = c.warm },
    QuickFixLine           = { bg = c.sel, bold = true },
    debugPC                = { bg = c.bg_dark },
    debugBreakpoint        = { fg = c.urgent, bg = c.bg_dark },

    -- Search climbs the ramp: every match is legible, the one you are standing
    -- on is the brightest slot in the palette. Lightness, not a second colour.
    Search                 = { fg = c.bg, bg = c.accent },
    IncSearch              = { fg = c.bg, bg = c.bright, bold = true },
    CurSearch              = { fg = c.bg, bg = c.bright, bold = true },

    -- messages
    ErrorMsg               = { fg = c.urgent, bold = true },
    WarningMsg             = { fg = c.warm },
    MoreMsg                = { fg = c.accent },
    ModeMsg                = { fg = c.fg, bold = true },
    MsgArea                = { fg = c.fg },
    MsgSeparator           = { fg = c.muted, bg = c.bg_dark },
    Question               = { fg = c.accent },

    -- completion menu / cmdline
    Pmenu                  = { fg = c.fg, bg = c.bg_dark },
    PmenuSel               = { fg = c.bg, bg = c.accent, bold = true },
    PmenuSbar              = { bg = c.bg_dark },
    PmenuThumb             = { bg = c.sel },
    PmenuMatch             = { fg = c.bright, bold = true },
    PmenuMatchSel          = { fg = c.bg, bg = c.accent, bold = true },
    PmenuKind              = { fg = c.accent, bg = c.bg_dark },
    PmenuKindSel           = { fg = c.bg, bg = c.accent },
    PmenuExtra             = { fg = c.muted, bg = c.bg_dark },
    PmenuExtraSel          = { fg = c.bg, bg = c.accent },
    WildMenu               = { fg = c.bg, bg = c.accent },

    -- statusline / tabline. The tab pair is yazi's: active is dark ink on the
    -- accent, inactive borrows the accent as text on the selection fill.
    StatusLine             = { fg = c.fg, bg = c.bg_dark },
    StatusLineNC           = { fg = c.muted, bg = c.bg_dark },
    TabLine                = { fg = c.accent, bg = c.sel },
    TabLineFill            = { bg = c.bg_dark },
    TabLineSel             = { fg = c.bg, bg = c.accent, bold = true },
    WinBar                 = { fg = c.accent, bold = true },
    WinBarNC               = { fg = c.muted },

    -- ------------------------------------------------------------------ syntax
    Comment                = { fg = c.dim, italic = true },
    Constant               = { fg = c.warm },
    String                 = { fg = c.soft },
    Character              = { fg = c.soft },
    Number                 = { fg = c.warm },
    Float                  = { fg = c.warm },
    Boolean                = { fg = c.warm },
    Identifier             = { fg = c.fg },
    Function               = { fg = c.bright_fg },
    Statement              = { fg = c.bright, bold = true },
    Conditional            = { fg = c.bright, bold = true },
    Repeat                 = { fg = c.bright, bold = true },
    Label                  = { fg = c.accent },
    Operator               = { fg = c.accent },
    Keyword                = { fg = c.bright, bold = true },
    Exception              = { fg = c.bright, bold = true },
    PreProc                = { fg = c.bright, bold = true },
    Include                = { fg = c.bright, bold = true },
    Define                 = { fg = c.ash },
    Macro                  = { fg = c.ash },
    PreCondit              = { fg = c.ash },
    Type                   = { fg = c.ash },
    StorageClass           = { fg = c.bright, bold = true },
    Structure              = { fg = c.ash },
    Typedef                = { fg = c.ash },
    Special                = { fg = c.warm },
    SpecialChar            = { fg = c.warm },
    SpecialComment         = { fg = c.mid, italic = true },
    Tag                    = { fg = c.bright, bold = true },
    Delimiter              = { fg = c.accent },
    Debug                  = { fg = c.urgent },
    Underlined             = { underline = true },
    Bold                   = { bold = true },
    Italic                 = { italic = true },
    Ignore                 = { fg = c.muted },
    -- The tmTheme's `invalid`: dark ink on the warm slab, the one inversion.
    Error                  = { fg = c.bg, bg = c.urgent },
    Todo                   = { fg = c.bg, bg = c.warm, bold = true },

    -- -------------------------------------------------------------------- diff
    -- The one place lightness alone is not enough: added and removed are
    -- opposites, not a ramp. Removed takes the warm slot; added stays slate.
    DiffAdd                = { bg = c.diff_add },
    DiffChange             = { bg = c.diff_change },
    DiffDelete             = { fg = c.urgent, bg = c.diff_delete },
    DiffText               = { bg = c.diff_text, bold = true },
    Added                  = { fg = c.soft },
    Changed                = { fg = c.accent },
    Removed                = { fg = c.urgent },
    diffAdded              = { fg = c.soft },
    diffRemoved            = { fg = c.urgent },
    diffChanged            = { fg = c.accent },
    diffOldFile            = { fg = c.urgent },
    diffNewFile            = { fg = c.soft },
    diffFile               = { fg = c.accent },
    diffLine               = { fg = c.accent },
    diffIndexLine          = { fg = c.muted },

    -- ------------------------------------------------------------------- spell
    SpellBad               = { undercurl = true, sp = c.urgent },
    SpellCap               = { undercurl = true, sp = c.warm },
    SpellLocal             = { undercurl = true, sp = c.accent },
    SpellRare              = { undercurl = true, sp = c.dim },

    -- ------------------------------------------------------------- diagnostics
    -- Four levels, and only the top one is warm: dunst's rule, where low takes
    -- the accent, normal is bright, and critical is the one thing that gets hue.
    DiagnosticError        = { fg = c.urgent },
    DiagnosticWarn         = { fg = c.warm },
    DiagnosticInfo         = { fg = c.accent },
    DiagnosticHint         = { fg = c.soft },
    DiagnosticOk           = { fg = c.soft },
    DiagnosticSignError    = { fg = c.urgent },
    DiagnosticSignWarn     = { fg = c.warm },
    DiagnosticSignInfo     = { fg = c.accent },
    DiagnosticSignHint     = { fg = c.soft },
    DiagnosticSignOk       = { fg = c.soft },
    DiagnosticVirtualTextError = { fg = c.urgent, italic = true },
    DiagnosticVirtualTextWarn  = { fg = c.warm, italic = true },
    DiagnosticVirtualTextInfo  = { fg = c.accent, italic = true },
    DiagnosticVirtualTextHint  = { fg = c.dim, italic = true },
    DiagnosticVirtualTextOk    = { fg = c.soft, italic = true },
    DiagnosticUnderlineError   = { undercurl = true, sp = c.urgent },
    DiagnosticUnderlineWarn    = { undercurl = true, sp = c.warm },
    DiagnosticUnderlineInfo    = { undercurl = true, sp = c.accent },
    DiagnosticUnderlineHint    = { undercurl = true, sp = c.soft },
    DiagnosticUnnecessary      = { fg = c.muted, italic = true },
    DiagnosticDeprecated       = { fg = c.urgent, strikethrough = true },

    -- --------------------------------------------------------------------- lsp
    LspReferenceText       = { bg = c.sel },
    LspReferenceRead       = { bg = c.sel },
    LspReferenceWrite      = { bg = c.sel },
    LspInlayHint           = { fg = c.muted, italic = true },
    LspCodeLens            = { fg = c.dim, italic = true },
    LspSignatureActiveParameter = { fg = c.bright, bold = true },
    LspInfoBorder          = { fg = c.accent, bg = c.bg_dark },

    -- -------------------------------------------------------------- treesitter
    ["@comment"]                 = { link = "Comment" },
    ["@comment.error"]           = { fg = c.bg, bg = c.urgent, bold = true },
    ["@comment.warning"]         = { fg = c.bg, bg = c.warm, bold = true },
    ["@comment.todo"]            = { fg = c.bg, bg = c.accent, bold = true },
    ["@comment.note"]            = { fg = c.bg, bg = c.soft, bold = true },

    ["@constant"]                = { fg = c.warm },
    ["@constant.builtin"]        = { fg = c.warm, italic = true },
    ["@constant.macro"]          = { fg = c.warm },
    ["@number"]                  = { fg = c.warm },
    ["@number.float"]            = { fg = c.warm },
    ["@boolean"]                 = { fg = c.warm },
    ["@character"]               = { fg = c.soft },
    ["@character.special"]       = { fg = c.warm },

    ["@string"]                  = { fg = c.soft },
    ["@string.documentation"]    = { fg = c.soft, italic = true },
    ["@string.escape"]           = { fg = c.warm },
    ["@string.regexp"]           = { fg = c.warm },
    ["@string.special"]          = { fg = c.warm },
    ["@string.special.url"]      = { fg = c.bright_fg, underline = true },
    ["@string.special.path"]     = { fg = c.soft, underline = true },

    ["@function"]                = { fg = c.bright_fg },
    ["@function.builtin"]        = { fg = c.bright_fg, italic = true },
    ["@function.call"]           = { fg = c.bright_fg },
    ["@function.macro"]          = { fg = c.bright_fg },
    ["@function.method"]         = { fg = c.bright_fg },
    ["@function.method.call"]    = { fg = c.bright_fg },
    ["@constructor"]             = { fg = c.ash },

    ["@keyword"]                 = { fg = c.bright, bold = true },
    ["@keyword.function"]        = { fg = c.bright, bold = true },
    ["@keyword.operator"]        = { fg = c.accent },
    ["@keyword.import"]          = { fg = c.bright, bold = true },
    ["@keyword.return"]          = { fg = c.bright, bold = true },
    ["@keyword.exception"]       = { fg = c.bright, bold = true },
    ["@keyword.conditional"]     = { fg = c.bright, bold = true },
    ["@keyword.repeat"]          = { fg = c.bright, bold = true },
    ["@keyword.directive"]       = { fg = c.ash },
    ["@keyword.coroutine"]       = { fg = c.bright, bold = true },

    ["@operator"]                = { fg = c.accent },
    ["@punctuation"]             = { fg = c.accent },
    ["@punctuation.bracket"]     = { fg = c.accent },
    ["@punctuation.delimiter"]   = { fg = c.accent },
    ["@punctuation.special"]     = { fg = c.accent },

    ["@variable"]                = { fg = c.fg },
    ["@variable.builtin"]        = { fg = c.soft, italic = true },
    ["@variable.parameter"]      = { fg = c.soft },
    ["@variable.member"]         = { fg = c.fg },
    ["@property"]                = { fg = c.fg },
    ["@field"]                   = { fg = c.fg },

    ["@type"]                    = { fg = c.ash },
    ["@type.builtin"]            = { fg = c.ash, italic = true },
    ["@type.definition"]         = { fg = c.ash },
    ["@type.qualifier"]          = { fg = c.bright, bold = true },
    ["@attribute"]               = { fg = c.soft },
    ["@module"]                  = { fg = c.fg },
    ["@module.builtin"]          = { fg = c.fg, italic = true },
    ["@label"]                   = { fg = c.accent },
    ["@none"]                    = {},

    -- Markup and tags reuse the keyword/string split, so an HTML file and a
    -- source file come out with the same texture.
    ["@tag"]                     = { fg = c.bright, bold = true },
    ["@tag.builtin"]             = { fg = c.bright, bold = true },
    ["@tag.attribute"]           = { fg = c.soft },
    ["@tag.delimiter"]           = { fg = c.accent },

    -- Headings walk the ramp down instead of picking six colours.
    ["@markup.heading"]          = { fg = c.bright, bold = true },
    ["@markup.heading.1"]        = { fg = c.bright, bold = true },
    ["@markup.heading.2"]        = { fg = c.fg, bold = true },
    ["@markup.heading.3"]        = { fg = c.bright_fg, bold = true },
    ["@markup.heading.4"]        = { fg = c.soft, bold = true },
    ["@markup.heading.5"]        = { fg = c.accent, bold = true },
    ["@markup.heading.6"]        = { fg = c.dim, bold = true },
    ["@markup.strong"]           = { fg = c.bright, bold = true },
    ["@markup.italic"]           = { fg = c.fg, italic = true },
    ["@markup.strikethrough"]    = { fg = c.muted, strikethrough = true },
    ["@markup.underline"]        = { underline = true },
    ["@markup.quote"]            = { fg = c.dim, italic = true },
    ["@markup.math"]             = { fg = c.warm },
    ["@markup.link"]             = { fg = c.bright_fg, underline = true },
    ["@markup.link.label"]       = { fg = c.accent },
    ["@markup.link.url"]         = { fg = c.dim, underline = true },
    ["@markup.raw"]              = { fg = c.soft },
    ["@markup.raw.block"]        = { fg = c.soft },
    ["@markup.list"]             = { fg = c.accent },
    ["@markup.list.checked"]     = { fg = c.soft },
    ["@markup.list.unchecked"]   = { fg = c.muted },
    ["@markup.environment"]      = { fg = c.ash },

    ["@diff.plus"]               = { fg = c.soft },
    ["@diff.minus"]              = { fg = c.urgent },
    ["@diff.delta"]              = { fg = c.accent },

    -- --------------------------------------------------------- semantic tokens
    ["@lsp.type.class"]          = { link = "@type" },
    ["@lsp.type.comment"]        = {},
    ["@lsp.type.decorator"]      = { link = "@attribute" },
    ["@lsp.type.enum"]           = { link = "@type" },
    ["@lsp.type.enumMember"]     = { link = "@constant" },
    ["@lsp.type.function"]       = { link = "@function" },
    ["@lsp.type.interface"]      = { link = "@type" },
    ["@lsp.type.keyword"]        = { link = "@keyword" },
    ["@lsp.type.macro"]          = { link = "@function.macro" },
    ["@lsp.type.method"]         = { link = "@function.method" },
    ["@lsp.type.namespace"]      = { link = "@module" },
    ["@lsp.type.number"]         = { link = "@number" },
    ["@lsp.type.operator"]       = { link = "@operator" },
    ["@lsp.type.parameter"]      = { link = "@variable.parameter" },
    ["@lsp.type.property"]       = { link = "@property" },
    ["@lsp.type.string"]         = { link = "@string" },
    ["@lsp.type.struct"]         = { link = "@type" },
    ["@lsp.type.type"]           = { link = "@type" },
    ["@lsp.type.typeParameter"]  = { link = "@type.definition" },
    ["@lsp.type.variable"]       = { link = "@variable" },
    ["@lsp.mod.deprecated"]      = { strikethrough = true },
    ["@lsp.typemod.variable.readonly"] = { link = "@constant" },
    ["@lsp.typemod.variable.defaultLibrary"] = { link = "@variable.builtin" },
    ["@lsp.typemod.function.defaultLibrary"] = { link = "@function.builtin" },
  }

  return vim.tbl_extend("force", g, M.plugin_groups(c))
end

---Groups for everything LazyVim actually puts on screen.
---@param c table
---@return table<string, vim.api.keyset.highlight>
function M.plugin_groups(c)
  return {
    -- ---------------------------------------------------------------- gitsigns
    -- The tmTheme's diff rule again: added stays slate, removed goes warm.
    GitSignsAdd            = { fg = c.soft },
    GitSignsChange         = { fg = c.accent },
    GitSignsDelete         = { fg = c.urgent },
    GitSignsAddNr          = { fg = c.soft },
    GitSignsChangeNr       = { fg = c.accent },
    GitSignsDeleteNr       = { fg = c.urgent },
    GitSignsAddLn          = { bg = c.diff_add },
    GitSignsChangeLn       = { bg = c.diff_change },
    GitSignsDeleteLn       = { bg = c.diff_delete },
    GitSignsCurrentLineBlame = { fg = c.muted, italic = true },
    GitSignsAddInline      = { bg = c.diff_text },
    GitSignsDeleteInline   = { fg = c.bg, bg = c.urgent },

    -- ------------------------------------------------------------------ snacks
    SnacksNormal           = { fg = c.fg, bg = c.bg_dark },
    SnacksNormalNC         = { fg = c.fg, bg = c.bg_dark },
    SnacksWinBar           = { fg = c.accent, bg = c.bg_dark, bold = true },
    SnacksWinBarNC         = { fg = c.muted, bg = c.bg_dark },
    SnacksBackdrop         = { bg = c.bg_darker },

    SnacksDashboardHeader  = { fg = c.accent },
    SnacksDashboardTitle   = { fg = c.accent, bold = true },
    SnacksDashboardDesc    = { fg = c.fg },
    SnacksDashboardIcon    = { fg = c.bright_fg },
    SnacksDashboardKey     = { fg = c.bright, bold = true },
    SnacksDashboardFooter  = { fg = c.dim, italic = true },
    SnacksDashboardSpecial = { fg = c.accent },
    SnacksDashboardDir     = { fg = c.muted },
    SnacksDashboardFile    = { fg = c.fg },
    SnacksDashboardNormal  = { fg = c.fg, bg = c.bg },

    SnacksIndent           = { fg = c.guide },
    SnacksIndentScope      = { fg = c.accent },
    SnacksIndentChunk      = { fg = c.accent },
    SnacksIndentBlank      = { fg = c.guide },

    SnacksPicker           = { fg = c.fg, bg = c.bg_dark },
    SnacksPickerBorder     = { fg = c.accent, bg = c.bg_dark },
    SnacksPickerTitle      = { fg = c.bg, bg = c.accent, bold = true },
    SnacksPickerBoxTitle   = { fg = c.bg, bg = c.accent, bold = true },
    SnacksPickerInput      = { fg = c.fg, bg = c.bg_line },
    SnacksPickerInputBorder = { fg = c.accent, bg = c.bg_line },
    SnacksPickerInputSearch = { fg = c.accent },
    SnacksPickerPrompt     = { fg = c.accent },
    SnacksPickerMatch      = { fg = c.bright, bold = true },
    SnacksPickerDir        = { fg = c.muted },
    SnacksPickerFile       = { fg = c.fg },
    SnacksPickerRow        = { fg = c.muted },
    SnacksPickerCol        = { fg = c.muted },
    SnacksPickerSelected   = { fg = c.bright_fg },
    SnacksPickerListCursorLine = { bg = c.sel },
    SnacksPickerPathHidden = { fg = c.dim },
    SnacksPickerPathIgnored = { fg = c.muted },
    SnacksPickerGitStatusUntracked = { fg = c.muted },
    SnacksPickerGitStatusModified  = { fg = c.accent },
    SnacksPickerGitStatusAdded     = { fg = c.soft },
    SnacksPickerGitStatusDeleted   = { fg = c.urgent },

    -- Three notification levels, the same three dunst draws on the desktop.
    SnacksNotifierInfo     = { fg = c.accent, bg = c.bg_dark },
    SnacksNotifierWarn     = { fg = c.warm, bg = c.bg_dark },
    SnacksNotifierError    = { fg = c.urgent, bg = c.bg_dark },
    SnacksNotifierDebug    = { fg = c.dim, bg = c.bg_dark },
    SnacksNotifierTrace    = { fg = c.grey, bg = c.bg_dark },
    SnacksNotifierBorderInfo  = { fg = c.accent, bg = c.bg_dark },
    SnacksNotifierBorderWarn  = { fg = c.warm, bg = c.bg_dark },
    SnacksNotifierBorderError = { fg = c.urgent, bg = c.bg_dark },
    SnacksNotifierTitleInfo   = { fg = c.accent, bold = true },
    SnacksNotifierTitleWarn   = { fg = c.warm, bold = true },
    SnacksNotifierTitleError  = { fg = c.urgent, bold = true },

    -- --------------------------------------------------------------- telescope
    TelescopeNormal        = { fg = c.fg, bg = c.bg_dark },
    TelescopeBorder        = { fg = c.accent, bg = c.bg_dark },
    TelescopeTitle         = { fg = c.bg, bg = c.accent, bold = true },
    TelescopePromptNormal  = { fg = c.fg, bg = c.bg_line },
    TelescopePromptBorder  = { fg = c.accent, bg = c.bg_line },
    TelescopePromptTitle   = { fg = c.bg, bg = c.accent, bold = true },
    TelescopePromptPrefix  = { fg = c.accent },
    TelescopePromptCounter = { fg = c.muted },
    TelescopeResultsNormal = { fg = c.fg, bg = c.bg_dark },
    TelescopeResultsBorder = { fg = c.accent, bg = c.bg_dark },
    TelescopeResultsTitle  = { fg = c.accent, bg = c.bg_dark },
    TelescopePreviewNormal = { fg = c.fg, bg = c.bg_dark },
    TelescopePreviewBorder = { fg = c.accent, bg = c.bg_dark },
    TelescopePreviewTitle  = { fg = c.bg, bg = c.accent, bold = true },
    TelescopePreviewLine   = { bg = c.sel },
    TelescopeSelection     = { fg = c.fg, bg = c.sel },
    TelescopeSelectionCaret = { fg = c.accent, bg = c.sel },
    TelescopeMultiSelection = { fg = c.bright_fg },
    TelescopeMultiIcon     = { fg = c.accent },
    TelescopeMatching      = { fg = c.bright, bold = true },

    -- --------------------------------------------------------------- which-key
    WhichKey               = { fg = c.accent },
    WhichKeyGroup          = { fg = c.bright, bold = true },
    WhichKeyDesc           = { fg = c.fg },
    WhichKeySeparator      = { fg = c.muted },
    WhichKeyIcon           = { fg = c.bright_fg },
    WhichKeyIconAzure      = { fg = c.accent },
    WhichKeyIconBlue       = { fg = c.accent },
    WhichKeyIconCyan       = { fg = c.mid },
    WhichKeyIconGreen      = { fg = c.soft },
    WhichKeyIconGrey       = { fg = c.muted },
    WhichKeyIconOrange     = { fg = c.warm },
    WhichKeyIconPurple     = { fg = c.ash },
    WhichKeyIconRed        = { fg = c.urgent },
    WhichKeyIconYellow     = { fg = c.bright },
    WhichKeyValue          = { fg = c.muted },
    WhichKeyFloat          = { bg = c.bg_dark },
    WhichKeyBorder         = { fg = c.accent, bg = c.bg_dark },
    WhichKeyNormal         = { fg = c.fg, bg = c.bg_dark },
    WhichKeyTitle          = { fg = c.bg, bg = c.accent, bold = true },

    -- -------------------------------------------------------------- blink.cmp
    BlinkCmpMenu           = { fg = c.fg, bg = c.bg_dark },
    BlinkCmpMenuBorder     = { fg = c.accent, bg = c.bg_dark },
    BlinkCmpMenuSelection  = { fg = c.bg, bg = c.accent, bold = true },
    BlinkCmpScrollBarThumb = { bg = c.sel },
    BlinkCmpScrollBarGutter = { bg = c.bg_dark },
    BlinkCmpLabel          = { fg = c.fg },
    BlinkCmpLabelDeprecated = { fg = c.muted, strikethrough = true },
    BlinkCmpLabelMatch     = { fg = c.bright, bold = true },
    BlinkCmpLabelDetail    = { fg = c.muted },
    BlinkCmpLabelDescription = { fg = c.muted },
    BlinkCmpKind           = { fg = c.accent },
    BlinkCmpSource         = { fg = c.muted },
    BlinkCmpGhostText      = { fg = c.muted, italic = true },
    BlinkCmpDoc            = { fg = c.fg, bg = c.bg_dark },
    BlinkCmpDocBorder      = { fg = c.accent, bg = c.bg_dark },
    BlinkCmpDocSeparator   = { fg = c.muted, bg = c.bg_dark },
    BlinkCmpSignatureHelp  = { fg = c.fg, bg = c.bg_dark },
    BlinkCmpSignatureHelpBorder = { fg = c.accent, bg = c.bg_dark },
    BlinkCmpSignatureHelpActiveParameter = { fg = c.bright, bold = true },

    -- ---------------------------------------------------------------- nvim-cmp
    CmpItemAbbr            = { fg = c.fg },
    CmpItemAbbrDeprecated  = { fg = c.muted, strikethrough = true },
    CmpItemAbbrMatch       = { fg = c.bright, bold = true },
    CmpItemAbbrMatchFuzzy  = { fg = c.bright, bold = true },
    CmpItemKind            = { fg = c.accent },
    CmpItemMenu            = { fg = c.muted },
    CmpGhostText           = { fg = c.muted, italic = true },

    -- ---------------------------------------------------------------- lazy.nvim
    LazyH1                 = { fg = c.bg, bg = c.accent, bold = true },
    LazyH2                 = { fg = c.accent, bold = true },
    LazyNormal             = { fg = c.fg, bg = c.bg_dark },
    LazyButton             = { fg = c.fg, bg = c.sel },
    LazyButtonActive       = { fg = c.bg, bg = c.accent, bold = true },
    LazySpecial            = { fg = c.accent },
    LazyProp               = { fg = c.muted },
    LazyValue              = { fg = c.soft },
    LazyDimmed             = { fg = c.muted },
    LazyComment            = { fg = c.dim, italic = true },
    LazyCommit             = { fg = c.warm },
    LazyCommitIssue        = { fg = c.accent },
    LazyCommitType         = { fg = c.bright, bold = true },
    LazyCommitScope        = { fg = c.ash, italic = true },
    LazyProgressDone       = { fg = c.soft, bold = true },
    LazyProgressTodo       = { fg = c.muted, bold = true },
    LazyReasonPlugin       = { fg = c.accent },
    LazyReasonEvent        = { fg = c.warm },
    LazyReasonKeys         = { fg = c.bright_fg },
    LazyReasonStart        = { fg = c.bright },
    LazyReasonRuntime      = { fg = c.ash },
    LazyReasonCmd          = { fg = c.soft },
    LazyReasonFt           = { fg = c.grey },
    LazyReasonSource       = { fg = c.mid },
    LazyReasonImport       = { fg = c.fg },
    LazyLocal              = { fg = c.urgent },
    LazyDir                = { fg = c.muted },
    LazyUrl                = { fg = c.dim, underline = true },
    LazyNoCond             = { fg = c.urgent },

    -- ------------------------------------------------------------------- mason
    MasonHeader            = { fg = c.bg, bg = c.accent, bold = true },
    MasonHighlight         = { fg = c.accent },
    MasonHighlightBlock    = { fg = c.bg, bg = c.accent },
    MasonHighlightBlockBold = { fg = c.bg, bg = c.accent, bold = true },
    MasonMuted             = { fg = c.muted },
    MasonMutedBlock        = { fg = c.fg, bg = c.sel },
    MasonMutedBlockBold    = { fg = c.fg, bg = c.sel, bold = true },
    MasonError             = { fg = c.urgent },
    MasonWarning           = { fg = c.warm },
    MasonHeading           = { fg = c.accent, bold = true },

    -- ------------------------------------------------------------------- noice
    NoiceCmdline           = { fg = c.fg, bg = c.bg_dark },
    NoiceCmdlinePopup      = { fg = c.fg, bg = c.bg_dark },
    NoiceCmdlinePopupBorder = { fg = c.accent, bg = c.bg_dark },
    NoiceCmdlinePopupTitle = { fg = c.bg, bg = c.accent, bold = true },
    NoiceCmdlineIcon       = { fg = c.accent },
    NoiceCmdlineIconSearch = { fg = c.warm },
    NoiceCmdlinePopupBorderSearch = { fg = c.warm, bg = c.bg_dark },
    NoiceConfirm           = { fg = c.fg, bg = c.bg_dark },
    NoiceConfirmBorder     = { fg = c.accent, bg = c.bg_dark },
    NoiceMini              = { fg = c.fg, bg = c.bg_dark },
    NoicePopup             = { fg = c.fg, bg = c.bg_dark },
    NoicePopupBorder       = { fg = c.accent, bg = c.bg_dark },
    NoiceVirtualText       = { fg = c.dim, italic = true },
    NoiceLspProgressTitle  = { fg = c.fg },
    NoiceLspProgressClient = { fg = c.accent },
    NoiceLspProgressSpinner = { fg = c.bright_fg },

    -- ----------------------------------------------------------------- trouble
    TroubleNormal          = { fg = c.fg, bg = c.bg_dark },
    TroubleNormalNC        = { fg = c.fg, bg = c.bg_dark },
    TroubleText            = { fg = c.fg },
    TroubleSource          = { fg = c.muted },
    TroubleCode            = { fg = c.muted },
    TroubleCount           = { fg = c.bg, bg = c.accent },
    TroubleFoldIcon        = { fg = c.accent },
    TroubleIndent          = { fg = c.guide },
    TroubleLocation        = { fg = c.muted },
    TroubleFile            = { fg = c.bright, bold = true },
    TroublePos             = { fg = c.muted },
    TroubleIconDirectory   = { fg = c.accent },

    -- ------------------------------------------------------------------- flash
    -- A jump label has to be unmissable, but it is not an error, so it takes
    -- the warm *neutral* rather than `urgent`. Rule 2 holds.
    FlashLabel             = { fg = c.bg, bg = c.warm, bold = true },
    FlashMatch             = { fg = c.bg, bg = c.accent },
    FlashCurrent           = { fg = c.bg, bg = c.bright },
    FlashBackdrop          = { fg = c.muted },

    -- ----------------------------------------------------------- todo-comments
    TodoBgFIX              = { fg = c.bg, bg = c.urgent, bold = true },
    TodoBgTODO             = { fg = c.bg, bg = c.accent, bold = true },
    TodoBgHACK             = { fg = c.bg, bg = c.warm, bold = true },
    TodoBgWARN             = { fg = c.bg, bg = c.warm, bold = true },
    TodoBgPERF             = { fg = c.bg, bg = c.ash, bold = true },
    TodoBgNOTE             = { fg = c.bg, bg = c.soft, bold = true },
    TodoBgTEST             = { fg = c.bg, bg = c.grey, bold = true },
    TodoFgFIX              = { fg = c.urgent },
    TodoFgTODO             = { fg = c.accent },
    TodoFgHACK             = { fg = c.warm },
    TodoFgWARN             = { fg = c.warm },
    TodoFgPERF             = { fg = c.ash },
    TodoFgNOTE             = { fg = c.soft },
    TodoFgTEST             = { fg = c.grey },
    TodoSignFIX            = { fg = c.urgent },
    TodoSignTODO           = { fg = c.accent },
    TodoSignHACK           = { fg = c.warm },
    TodoSignWARN           = { fg = c.warm },
    TodoSignPERF           = { fg = c.ash },
    TodoSignNOTE           = { fg = c.soft },
    TodoSignTEST           = { fg = c.grey },

    -- -------------------------------------------------------- treesitter-context
    TreesitterContext          = { bg = c.bg_line },
    TreesitterContextLineNumber = { fg = c.muted, bg = c.bg_line },
    TreesitterContextBottom    = { underline = true, sp = c.border },
    TreesitterContextSeparator = { fg = c.border },

    -- -------------------------------------------------------------- bufferline
    BufferLineFill             = { bg = c.bg_darker },
    BufferLineBackground       = { fg = c.muted, bg = c.bg_dark },
    BufferLineBufferVisible    = { fg = c.accent, bg = c.bg_dark },
    BufferLineBufferSelected   = { fg = c.fg, bg = c.bg, bold = true, italic = false },
    BufferLineNumbersSelected  = { fg = c.fg, bg = c.bg, bold = true },
    BufferLineIndicatorSelected = { fg = c.accent, bg = c.bg },
    BufferLineSeparator        = { fg = c.bg_darker, bg = c.bg_dark },
    BufferLineSeparatorVisible = { fg = c.bg_darker, bg = c.bg_dark },
    BufferLineSeparatorSelected = { fg = c.bg_darker, bg = c.bg },
    BufferLineModified         = { fg = c.warm, bg = c.bg_dark },
    BufferLineModifiedVisible  = { fg = c.warm, bg = c.bg_dark },
    BufferLineModifiedSelected = { fg = c.warm, bg = c.bg },
    BufferLineCloseButton         = { fg = c.muted, bg = c.bg_dark },
    BufferLineCloseButtonVisible  = { fg = c.accent, bg = c.bg_dark },
    BufferLineCloseButtonSelected = { fg = c.urgent, bg = c.bg },
    BufferLineError            = { fg = c.urgent, bg = c.bg_dark },
    BufferLineErrorSelected    = { fg = c.urgent, bg = c.bg },
    BufferLineWarning          = { fg = c.warm, bg = c.bg_dark },
    BufferLineWarningSelected  = { fg = c.warm, bg = c.bg },
    BufferLineInfo             = { fg = c.accent, bg = c.bg_dark },
    BufferLineInfoSelected     = { fg = c.accent, bg = c.bg },
    BufferLineHint             = { fg = c.soft, bg = c.bg_dark },
    BufferLineHintSelected     = { fg = c.soft, bg = c.bg },

    -- ------------------------------------------------------------------- misc
    IlluminatedWordText    = { bg = c.sel },
    IlluminatedWordRead    = { bg = c.sel },
    IlluminatedWordWrite   = { bg = c.sel },
    MiniIndentscopeSymbol  = { fg = c.accent },
    MiniStatuslineModeNormal  = { fg = c.bg, bg = c.accent, bold = true },
    MiniStatuslineModeInsert  = { fg = c.bg, bg = c.bright, bold = true },
    MiniStatuslineModeVisual  = { fg = c.bg, bg = c.bright_fg, bold = true },
    MiniStatuslineModeReplace = { fg = c.bg, bg = c.urgent, bold = true },
    MiniStatuslineModeCommand = { fg = c.bg, bg = c.warm, bold = true },
    NavicText              = { fg = c.fg },
    NavicSeparator         = { fg = c.muted },
    RainbowDelimiterRed    = { fg = c.accent },
    RainbowDelimiterYellow = { fg = c.soft },
    RainbowDelimiterBlue   = { fg = c.ash },
    RainbowDelimiterOrange = { fg = c.warm },
    RainbowDelimiterGreen  = { fg = c.bright_fg },
    RainbowDelimiterViolet = { fg = c.grey },
    RainbowDelimiterCyan   = { fg = c.mid },

    -- nvim-notify (snacks handles notifications by default, but trouble and
    -- some plugins still draw through these).
    NotifyERRORBorder      = { fg = c.urgent },
    NotifyWARNBorder       = { fg = c.warm },
    NotifyINFOBorder       = { fg = c.accent },
    NotifyDEBUGBorder      = { fg = c.muted },
    NotifyTRACEBorder      = { fg = c.grey },
    NotifyERRORTitle       = { fg = c.urgent, bold = true },
    NotifyWARNTitle        = { fg = c.warm, bold = true },
    NotifyINFOTitle        = { fg = c.accent, bold = true },
    NotifyDEBUGTitle       = { fg = c.muted },
    NotifyTRACETitle       = { fg = c.grey },
    NotifyBackground       = { bg = c.bg_dark },
  }
end

function M.load()
  if vim.g.colors_name then
    vim.cmd("highlight clear")
  end
  if vim.fn.exists("syntax_on") == 1 then
    vim.cmd("syntax reset")
  end

  vim.o.termguicolors = true
  vim.o.background = "dark"
  vim.g.colors_name = "solitude"

  for i, hex in ipairs(P.ansi) do
    vim.g["terminal_color_" .. (i - 1)] = hex
  end

  for name, spec in pairs(M.groups()) do
    vim.api.nvim_set_hl(0, name, spec)
  end
end

return M
