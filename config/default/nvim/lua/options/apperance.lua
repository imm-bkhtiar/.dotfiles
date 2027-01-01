local M = {}

local palette = {
  fg = "#C6CCE5",
  muted = "#aaaaaa",
  subtle = "#373B41",
  dim = "#333333",
  white = "#ffffff",
  code_bg = "#282e39",
  git_untracked = "#de5959",
  git_modified = "#72a787",
  diag_error = "#f7768e",
  diag_warn = "#e0af68",
  diag_info = "#0db9d7",
  diag_hint = "#1abc9c",
}

local function apply_highlights()
  local hl = {
    -- Core / Window
    Normal = { bg = "none" },
    NormalNC = { bg = "none" },
    NormalFloat = { bg = "none" },
    FloatBorder = { fg = palette.fg, bg = "none" },
    MasonBorder = { fg = palette.fg, bg = "none" },
    LazyBorder = { fg = palette.fg, bg = "none" },

    -- Editor UI
    CursorLine = { bg = "none" },
    CursorLineNr = { fg = palette.fg, bg = "none" },
    LineNr = { fg = palette.subtle, bg = "none" },
    WinSeparator = { fg = palette.subtle, bg = "none" },
    Folded = { fg = palette.white, bg = "none" },
    SignColumn = { fg = palette.dim, bg = "none" },
    EndOfBuffer = { fg = palette.dim, bg = "none" },
    MatchParen = { fg = palette.fg, bg = palette.subtle, bold = true },

    -- Statusline
    StatusLine = { bg = "none" },
    StatusLineNC = { bg = "none" },

    -- Markdown / Headings
    RenderMarkdownCode = { bg = palette.code_bg, bold = true },
    Title = { fg = palette.fg, bold = true },

    -- blink.cmp
    BlinkCmpMenu = { fg = palette.fg, bg = "none" },
    BlinkCmpMenuBorder = { fg = palette.fg, bg = "none" },
    BlinkCmpMenuSelection = { fg = palette.fg, bg = "none" },
    BlinkCmpLabel = { fg = palette.fg, bg = "none" },
    BlinkCmpDoc = { fg = palette.muted, bg = "none" },
    BlinkCmpDocBorder = { fg = palette.fg, bg = "none" },

    -- neo-tree
    NeoTreeNormal = { fg = palette.fg, bg = "none" },
    NeoTreeIndentMarker = { fg = palette.subtle, bg = "none" },
    NeoTreeGitUntracked = { fg = palette.git_untracked, bg = "none" },
    NeoTreeGitModified = { fg = palette.git_modified, bg = "none" },

    -- Diagnostics (floating window)
    DiagnosticFloatingError = { fg = palette.diag_error },
    DiagnosticFloatingWarn = { fg = palette.diag_warn },
    DiagnosticFloatingInfo = { fg = palette.diag_info },
    DiagnosticFloatingHint = { fg = palette.diag_hint },
  }

  for group, spec in pairs(hl) do
    vim.api.nvim_set_hl(0, group, spec)
  end
end

function M.set_color(color)
  color = color or "retrobox"
  vim.cmd.colorscheme(color)
  apply_highlights()
end

local default_guicursor = {
  "n-v-c:block", -- Normal, Visual, Command pakai block
  "i-ci:block", -- Insert & Command-line insert pakai block (ganti ke "i-ci:ver25" kalau mau garis vertikal)
  "r:hor20", -- Replace pakai garis horizontal
  "a:blinkwait300-blinkon200-blinkoff150", -- Kedipan cursor
}

function M.setup(opts)
  opts = opts or {}

  vim.opt.cursorline = true
  vim.opt.termguicolors = true
  vim.opt.winblend = 0
  vim.opt.wildoptions = "pum"
  vim.opt.pumblend = 5
  vim.opt.background = "dark"
  vim.opt.fillchars:append({ eob = " " })
  vim.opt.guicursor = opts.guicursor or default_guicursor

  local group = vim.api.nvim_create_augroup("UserAppearance", { clear = true })
  vim.api.nvim_create_autocmd("ColorScheme", {
    group = group,
    callback = apply_highlights,
  })

  M.set_color(opts.colorscheme or "catppuccin")
end

return M
