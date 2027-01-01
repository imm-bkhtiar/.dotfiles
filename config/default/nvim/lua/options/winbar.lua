local M = {}

local default_opts = {
  ignored_filetypes = {
    ["neo-tree"] = true,
    ["netrw"] = true,
  },
  ignored_buftypes = {
    ["terminal"] = true,
  },
  powerline = {
    count_right = "",
    path_right = "",
    mod_left = "",
    mod_right = "",
  },
  colors = {
    fg = "#C6CCE5",       -- warna teks / path
    muted = "#373B41",    -- warna [No Name] & WinBarNC
    modified = "#e0af68", -- warna kapsul modified [+]
    count = "#72a787",    -- warna kapsul [total]
    badge_fg = "#1e222a", -- kontras di dalam kapsul count & modified
    path_bg = "#3d4757",  -- background segmen path (nyambung ke statusline)
    bg = "none",
  },
}

local state = {
  opts = vim.deepcopy(default_opts),
}

local function setup_hl(colors)
  local hl = {
    WinBar = { fg = colors.fg, bg = colors.bg },
    WinBarNC = { fg = colors.muted, bg = colors.bg },

    -- Kapsul [total] (hijau #72a787) +  ke path_bg
    WinbarCount = { fg = colors.badge_fg, bg = colors.count, bold = true },
    WinbarSepCount = { fg = colors.count, bg = colors.path_bg },

    -- Segmen path (nyambung ke statusline)
    WinbarPath = { fg = colors.fg, bg = colors.path_bg },
    WinbarEmpty = { fg = colors.muted, bg = colors.path_bg, italic = true },
    WinbarSepPath = { fg = colors.path_bg, bg = colors.bg },

    -- Kapsul modified [+] (kuning #e0af68), bentuk sama seperti StatusPosition
    WinbarSepModStart = { fg = colors.modified, bg = colors.path_bg },
    WinbarMod = { fg = colors.badge_fg, bg = colors.modified, bold = true },
    WinbarSepModEnd = { fg = colors.modified, bg = colors.bg },
  }

  for group, spec in pairs(hl) do
    vim.api.nvim_set_hl(0, group, spec)
  end
end

local function is_ignored(buf)
  local bt = vim.bo[buf].buftype
  local ft = vim.bo[buf].filetype
  return state.opts.ignored_buftypes[bt] or state.opts.ignored_filetypes[ft] or false
end

local function editor_buf_count()
  local count = 0
  for _, b in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_valid(b)
      and vim.bo[b].buflisted
      and vim.bo[b].buftype == ""
      and vim.api.nvim_buf_get_name(b) ~= ""
      and not state.opts.ignored_filetypes[vim.bo[b].filetype]
      and vim.b[b].term_role ~= "bottom"
      and vim.b[b].term_role ~= "main"
    then
      count = count + 1
    end
  end
  return count
end

local function format_display_path(buf)
  local name = vim.api.nvim_buf_get_name(buf)
  if name == "" then
    return "%#WinbarEmpty# [No Name] "
  end

  local cwd = vim.fn.getcwd(-1, -1)
  local full = vim.fn.fnamemodify(name, ":p")
  local root = vim.fn.fnamemodify(cwd, ":p"):gsub("/$", "") .. "/"

  local display
  if vim.startswith(full, root) then
    local rel = vim.fn.fnamemodify(name, ":."):gsub("^%./", "")
    display = "./" .. rel
  else
    display = vim.fn.fnamemodify(name, ":~")
  end

  return string.format("%%#WinbarPath# %s ", display)
end

function M.winbar()
  local buf = vim.api.nvim_get_current_buf()
  if is_ignored(buf) then
    return ""
  end

  local p = state.opts.powerline
  local total = editor_buf_count()
  local modified = vim.bo[buf].modified
  local path_seg = format_display_path(buf)

  local parts = {
    " ",
    "%#WinbarCount#",
    string.format(" [%d] ", total),
    "%#WinbarSepCount#",
    p.count_right,
    path_seg,
  }

  if modified then
    table.insert(parts, "%#WinbarSepModStart#")
    table.insert(parts, p.mod_left)
    table.insert(parts, "%#WinbarMod# [+] ")
    table.insert(parts, "%#WinbarSepModEnd#")
    table.insert(parts, p.mod_right)
  else
    table.insert(parts, "%#WinbarSepPath#")
    table.insert(parts, p.path_right)
  end

  table.insert(parts, "%#WinBar#")
  return table.concat(parts)
end

function M.setup(opts)
  state.opts = vim.tbl_deep_extend("force", default_opts, opts or {})
  setup_hl(state.opts.colors)

  local group = vim.api.nvim_create_augroup("UserWinbar", { clear = true })

  vim.api.nvim_create_autocmd({ "BufEnter", "BufWinEnter", "WinEnter" }, {
    group = group,
    callback = function()
      local buf = vim.api.nvim_get_current_buf()
      local cfg = vim.api.nvim_win_get_config(0)

      if cfg.relative ~= "" or is_ignored(buf) then
        return
      end
      vim.wo.winbar = "%!v:lua.require('options.winbar').winbar()"
    end,
  })

  vim.api.nvim_create_autocmd("ColorScheme", {
    group = group,
    callback = function()
      setup_hl(state.opts.colors)
    end,
  })
end

return M
