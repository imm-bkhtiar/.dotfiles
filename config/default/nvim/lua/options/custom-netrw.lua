local M = {}


vim.g.netrw_keepdir = 0
vim.g.netrw_banner = 0
vim.g.netrw_altv = 1
vim.g.netrw_liststyle = 3
vim.g.netrw_winsize = 30
vim.g.netrw_hide = 1
vim.g.netrw_list_hide = [[\(^\|\s\s\)\zs\.\S\+]]


local prev_buf_by_win = {}
local last_netrw_dir = nil

-- ============================================================================
-- Custom icons & warna per bahasa
-- ============================================================================
local icons_ns = vim.api.nvim_create_namespace("netrw_custom_icons")

local function load_icons()
  for _, mod in ipairs({ "options.icons", "icons", "ui.icons", "utils.icons" }) do
    local ok, tbl = pcall(require, mod)
    if ok and type(tbl) == "table" then
      return tbl
    end
  end
  return nil
end

local icons = load_icons()

local ext_to_lang = {
  lua = "lua",
  js = "javascript",
  mjs = "javascript",
  cjs = "javascript",
  ts = "typescript",
  mts = "typescript",
  cts = "typescript",
  jsx = "javascript_react",
  tsx = "typescript_react",
  html = "html",
  htm = "html",
  css = "css",
  scss = "scss",
  sass = "scss",
  json = "json",
  jsonc = "json",
  yaml = "yaml",
  yml = "yaml",
  toml = "toml",
  md = "markdown",
  markdown = "markdown",
  py = "python",
  rs = "rust",
  go = "go",
  c = "c",
  h = "c",
  cpp = "cpp",
  cc = "cpp",
  hpp = "cpp",
  cs = "csharp",
  java = "java",
  kt = "kotlin",
  kts = "kotlin",
  php = "php",
  sh = "shell",
  bash = "bash",
  zsh = "shell",
  vim = "vim",
  sql = "sql",
}

local file_to_lang = {
  [".gitignore"] = "gitignore",
  ["dockerfile"] = "docker",
  ["docker-compose.yml"] = "docker",
  ["docker-compose.yaml"] = "docker",
}

local lang_colors = {
  lua = "#89b4fa",              -- biru
  javascript = "#f9e2af",       -- kuning
  typescript = "#74c7ec",       -- biru muda
  javascript_react = "#89dceb", -- cyan
  typescript_react = "#89b4fa", -- biru
  json = "#f9e2af",             -- kuning
  yaml = "#fab387",             -- oranye
  toml = "#cba6f7",             -- ungu
  html = "#f38ba8",             -- merah/pink
  css = "#89b4fa",              -- biru
  scss = "#f5c2e7",             -- pink muda
  markdown = "#a6e3a1",         -- hijau
  python = "#f9e2af",           -- kuning
  rust = "#fab387",             -- oranye
  go = "#89dceb",               -- cyan
  bash = "#a6e3a1",             -- hijau
  shell = "#a6e3a1",            -- hijau
  docker = "#89b4fa",           -- biru
  git = "#f38ba8",              -- merah
  gitignore = "#6c7086",        -- abu
  vim = "#a6e3a1",              -- hijau
  sql = "#cba6f7",              -- ungu
}

local lang_hl_map = {}

local function setup_netrw_hl()
  vim.api.nvim_set_hl(0, "netrwTreeBar", { fg = "#585b70" })
  vim.api.nvim_set_hl(0, "netrwDir", { fg = "#89b4fa", bold = true })
  vim.api.nvim_set_hl(0, "netrwClassify", { fg = "#94e2d5" })
  vim.api.nvim_set_hl(0, "netrwLink", { fg = "#cba6f7" })

  for _, grp in ipairs({
    "netrwPlain",
    "netrwExe",
    "netrwCompress",
    "netrwSpecFile",
    "netrwBak",
    "netrwCoreDump",
    "netrwLib",
    "netrwMakeFile",
    "netrwQuickHelp",
    "netrwVersion",
  }) do
    vim.api.nvim_set_hl(0, grp, { link = "Normal" })
  end

  for lang, fg in pairs(lang_colors) do
    local hl_name = "NetrwIcon_" .. lang
    vim.api.nvim_set_hl(0, hl_name, { fg = fg })
    lang_hl_map[lang] = hl_name
  end

  vim.api.nvim_set_hl(0, "NetrwIcon_dir", { fg = "#89b4fa", bold = true })
  vim.api.nvim_set_hl(0, "NetrwIcon_symlink", { fg = "#cba6f7" })
  vim.api.nvim_set_hl(0, "NetrwIcon_default", { fg = "#cdd6f4" })
end

local function get_icon(name, is_dir, is_symlink)
  if not icons then return nil, nil end

  if is_symlink then
    local icon = (icons.tree and icons.tree.symlink)
      or (icons.files and icons.files.symlink)
      or ""
    return icon, "NetrwIcon_symlink"
  end

  if is_dir then
    local icon = (icons.tree and icons.tree.folder)
      or (icons.files and icons.files.folder_closed)
      or ""
    return icon, "NetrwIcon_dir"
  end

  local lower = name:lower()
  local lang_key = file_to_lang[lower]
  if not lang_key then
    local ext = vim.fn.fnamemodify(name, ":e"):lower()
    lang_key = ext_to_lang[ext]
  end

  if lang_key and icons.languages and icons.languages[lang_key] then
    return icons.languages[lang_key], lang_hl_map[lang_key] or "NetrwIcon_default"
  end

  local fallback = (icons.files and icons.files.file) or "󰈙"
  return fallback, "NetrwIcon_default"
end

local function apply_netrw_icons(buf)
  if not icons then return end
  if not (buf and vim.api.nvim_buf_is_valid(buf)) then return end
  if vim.bo[buf].filetype ~= "netrw" then return end

  vim.api.nvim_buf_clear_namespace(buf, icons_ns, 0, -1)

  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  for i, line in ipairs(lines) do
    local trimmed = vim.trim(line)
    if trimmed ~= ""
      and not trimmed:match('^"')
      and not trimmed:match("^=")
      and not trimmed:match("^%.%./")
    then
      local is_symlink = trimmed:match("@$") ~= nil
      local is_dir = trimmed:match("/$") ~= nil
      local clean = trimmed:gsub("[/*@|]+$", "")
      local icon, hl = get_icon(clean, is_dir, is_symlink)

      if icon then
        local first_non_ws = line:find("%S")
        if first_non_ws then
          pcall(vim.api.nvim_buf_set_extmark, buf, icons_ns, i - 1, first_non_ws - 1, {
            virt_text = { { icon .. " ", hl or "NetrwIcon_default" } },
            virt_text_pos = "inline",
          })
        end
      end
    end
  end
end

local icon_group = vim.api.nvim_create_augroup("NetrwCustomIcons", { clear = true })
local icon_timer = nil

local function schedule_icons(buf)
  if icon_timer then
    icon_timer:stop()
  end
  icon_timer = vim.defer_fn(function()
    apply_netrw_icons(buf)
  end, 30)
end

vim.api.nvim_create_autocmd({ "FileType", "BufWinEnter", "TextChanged" }, {
  group = icon_group,
  callback = function(ev)
    if vim.bo[ev.buf].filetype == "netrw" then
      schedule_icons(ev.buf)
    end
  end,
})

-- ============================================================================
-- Logika toggle & sinkronisasi netrw
-- ============================================================================
local function is_restorable_buf(buf)
  if not (buf and vim.api.nvim_buf_is_valid(buf)) then return false end
  if vim.bo[buf].filetype == "netrw" then return false end
  if vim.bo[buf].buftype == "terminal" then return true end
  return vim.bo[buf].buflisted
end

local function find_main_term_win()
  local cur_tab = vim.api.nvim_get_current_tabpage()
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(cur_tab)) do
    local cfg = vim.api.nvim_win_get_config(win)
    if cfg.relative == "" then
      local buf = vim.api.nvim_win_get_buf(win)
      if vim.b[buf].term_role == "main" then
        return win
      end
    end
  end
  return nil
end

local function save_netrw_dir(buf)
  local dir = vim.b[buf].netrw_curdir
  if dir and dir ~= "" and vim.fn.isdirectory(dir) == 1 then
    last_netrw_dir = dir
  end
end

local function restore_win_buf(win, fallback_cwd)
  local prev = prev_buf_by_win[win]
  prev_buf_by_win[win] = nil

  if is_restorable_buf(prev) then
    vim.api.nvim_win_set_buf(win, prev)
    return true
  end

  if #vim.api.nvim_list_wins() == 1 then
    local ok, term = pcall(require, "options.terminal")
    if ok and term.open_main_term then
      term.open_main_term(fallback_cwd)
      return true
    end
  end

  return false
end

function M.sync_to_cwd(cwd)
  cwd = cwd or vim.fn.getcwd(-1, -1)
  if vim.fn.isdirectory(cwd) ~= 1 then return end

  last_netrw_dir = cwd

  for _, win in ipairs(vim.api.nvim_list_wins()) do
    local buf = vim.api.nvim_win_get_buf(win)
    if vim.bo[buf].filetype == "netrw" then
      vim.api.nvim_win_call(win, function()
        vim.cmd("Explore " .. vim.fn.fnameescape(cwd))
      end)
      schedule_icons(buf)
    end
  end
end

function M.toggle(is_left)
  local cwd = vim.fn.getcwd(-1, -1)
  local target_dir = (last_netrw_dir and vim.fn.isdirectory(last_netrw_dir) == 1) and last_netrw_dir or cwd
  local cur_win = vim.api.nvim_get_current_win()
  local cur_buf = vim.api.nvim_get_current_buf()

  if vim.bo[cur_buf].filetype == "netrw" then
    save_netrw_dir(cur_buf)
    if not restore_win_buf(cur_win, cwd) then
      if #vim.api.nvim_list_wins() > 1 then
        vim.api.nvim_win_close(cur_win, true)
      end
    end
    return
  end

  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if win ~= cur_win then
      local buf = vim.api.nvim_win_get_buf(win)
      if vim.bo[buf].filetype == "netrw" then
        save_netrw_dir(buf)
        prev_buf_by_win[win] = nil
        vim.api.nvim_win_close(win, true)
        return
      end
    end
  end

  if is_left then
    local main_win = find_main_term_win()
    if main_win and vim.api.nvim_win_is_valid(main_win) then
      local main_buf = vim.api.nvim_win_get_buf(main_win)
      if is_restorable_buf(main_buf) then
        prev_buf_by_win[main_win] = main_buf
      end
      vim.api.nvim_set_current_win(main_win)
      vim.cmd("Explore " .. vim.fn.fnameescape(target_dir))
    else
      vim.cmd("leftabove 30vsplit | Explore " .. vim.fn.fnameescape(target_dir))
    end
  else
    if is_restorable_buf(cur_buf) then
      prev_buf_by_win[cur_win] = cur_buf
    end
    vim.cmd("Explore " .. vim.fn.fnameescape(target_dir))
  end

  schedule_icons(vim.api.nvim_get_current_buf())
end

local hl_group = vim.api.nvim_create_augroup("NetrwHighlights", { clear = true })

setup_netrw_hl()

vim.api.nvim_create_autocmd("ColorScheme", {
  group = hl_group,
  callback = function()
    setup_netrw_hl()
    local cur_buf = vim.api.nvim_get_current_buf()
    if vim.bo[cur_buf].filetype == "netrw" then
      schedule_icons(cur_buf)
    end
  end,
})

vim.keymap.set("n", "<leader>e", function() M.toggle(false) end, { desc = "Toggle :Ex at last dir" })
vim.keymap.set("n", "<leader>E", function() M.toggle(true) end, { desc = "Toggle :Lex at last dir" })

return M
