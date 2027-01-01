local M = {}

local default_opts = {
  laststatus = 3,
  git_refresh_interval = 5000, -- ms fallback cache TTL
  colors = {
    accent_fg = "#282A2E",
    accent_bg = "#C6CCE5",
    path_fg = "#C6CCE5",
    path_bg = "#3d4757",
    git_fg = "#C6CCE5",
    git_bg = "#373B41",
    ft_fg = "#C6CCE5",
    ft_bg = "#373B41",
    sep_accent = "#C6CCE5",
    sep_path = "#3d4757",
    sep_git = "#373B41",
    bg_none = "NONE",
  },
}

local state = {
  opts = vim.deepcopy(default_opts),
  git_branch = "",
  git_cwd = nil,
  git_updated_at = 0,
}

local modes = {
  n = "NORMAL",
  no = "O-PENDING",
  nov = "O-PENDING",
  noV = "O-PENDING",
  ["\22"] = "V-BLOCK",
  niI = "INSERT",
  niR = "REPLACE",
  niV = "VIRTUAL",
  v = "VISUAL",
  V = "V-LINE",
  ["\22\19"] = "V-BLOCK",
  s = "SELECT",
  S = "S-LINE",
  ["\19"] = "S-BLOCK",
  i = "INSERT",
  ic = "INSERT",
  ix = "INSERT",
  R = "REPLACE",
  Rc = "REPLACE",
  Rx = "REPLACE",
  Rv = "V-REPLACE",
  c = "COMMAND",
  cv = "EX",
  ce = "EX",
  r = "PROMPT",
  rm = "MORE",
  ["r?"] = "CONFIRM",
  ["!"] = "SHELL",
  t = "TERMINAL",
}

local function setup_hl(colors)
  local hl = {
    StatusModeN = { fg = colors.accent_fg, bg = colors.accent_bg, bold = true },
    StatusPath = { fg = colors.path_fg, bg = colors.path_bg },
    StatusGit = { fg = colors.git_fg, bg = colors.git_bg },
    StatusNC = { fg = "NONE", bg = colors.bg_none },
    StatusPosition = { fg = colors.accent_fg, bg = colors.accent_bg, bold = true },
    StatusFileType = { fg = colors.ft_fg, bg = colors.ft_bg },

    SeparatorStatus = { fg = colors.sep_accent, bg = colors.path_bg },
    SeparatorPath = { fg = colors.sep_path, bg = colors.git_bg },
    SeparatorGit = { fg = colors.sep_git, bg = colors.bg_none },
    SeparatorPosition = { fg = colors.sep_accent, bg = colors.path_bg },
    SeparatorFileType = { fg = colors.sep_git, bg = colors.bg_none },
  }

  for group, spec in pairs(hl) do
    vim.api.nvim_set_hl(0, group, spec)
  end
end

local function refresh_git_branch(force)
  local cwd = vim.fn.getcwd(-1, -1)
  local now = vim.uv.now()

  if not force
    and state.git_cwd == cwd
    and (now - state.git_updated_at) < state.opts.git_refresh_interval
  then
    return
  end

  state.git_cwd = cwd
  state.git_updated_at = now

  local handle = io.popen("git -C " .. vim.fn.shellescape(cwd) .. " rev-parse --abbrev-ref HEAD 2>/dev/null")
  if not handle then
    state.git_branch = ""
    return
  end

  local branch = handle:read("*l")
  handle:close()

  if branch and branch ~= "" then
    state.git_branch = " " .. branch
  else
    state.git_branch = "!GIT"
  end
end

function M.mode()
  local m = vim.api.nvim_get_mode().mode
  return modes[m] or m:upper()
end

function M.parent_name()
  local cwd = vim.fn.getcwd(-1, -1)
  local root_name = vim.fn.fnamemodify(cwd, ":t")
  return root_name ~= "" and root_name or "-"
end

function M.git_branch()
  refresh_git_branch(false)
  return state.git_branch
end

function M.current_time()
  return os.date("󰥔 %H:%M")
end

local function build_statusline()
  return table.concat({
    "%#StatusModeN#",
    "  %{v:lua.require('options.statusline').mode()} ",
    "%#SeparatorStatus#",
    "",
    "%#StatusPath#",
    " %{v:lua.require('options.statusline').parent_name()} ",
    "%#SeparatorPath#",
    "",
    "%#StatusGit#",
    " %{v:lua.require('options.statusline').git_branch()} ",
    "%#SeparatorGit#",
    "",
    "%#StatusNC#",
    "%=",
    "%#SeparatorFileType#",
    "",
    "%#StatusFileType#",
    " %Y ",
    "%#SeparatorPosition#",
    "",
    "%#StatusPosition#",
    " %l/%L | %c ",
  })
end

function M.setup(opts)
  state.opts = vim.tbl_deep_extend("force", default_opts, opts or {})

  setup_hl(state.opts.colors)
  refresh_git_branch(true)

  vim.opt.laststatus = state.opts.laststatus
  vim.opt.statusline = build_statusline()

  local group = vim.api.nvim_create_augroup("UserStatusline", { clear = true })

  vim.api.nvim_create_autocmd("ColorScheme", {
    group = group,
    callback = function()
      setup_hl(state.opts.colors)
    end,
  })

  vim.api.nvim_create_autocmd({ "BufEnter", "FocusGained", "DirChanged" }, {
    group = group,
    callback = function()
      refresh_git_branch(true)
    end,
  })
end

return M
