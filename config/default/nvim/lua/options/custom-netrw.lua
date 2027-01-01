local M = {}

local icons_ns = vim.api.nvim_create_namespace("netrw_custom_icons")

local default_opts = {
  winsize = 30,
  keymap_toggle = "<leader>e",
  keymap_left = "<leader>E",
  icon_modules = { "options.icons", "icons", "ui.icons", "utils.icons" },
  extra_file_to_lang = {},
  extra_lang_colors = {},
}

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
  bash = "shell",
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
  lua = "#89b4fa",
  javascript = "#f9e2af",
  typescript = "#74c7ec",
  javascript_react = "#89dceb",
  typescript_react = "#89b4fa",
  json = "#f9e2af",
  yaml = "#fab387",
  toml = "#cba6f7",
  html = "#f38ba8",
  css = "#89b4fa",
  scss = "#f5c2e7",
  markdown = "#a6e3a1",
  python = "#f9e2af",
  rust = "#fab387",
  go = "#89dceb",
  shell = "#a6e3a1",
  docker = "#89b4fa",
  git = "#f38ba8",
  gitignore = "#6c7086",
  vim = "#a6e3a1",
  sql = "#cba6f7",
}

local state = {
  opts = vim.deepcopy(default_opts),
  icons = nil,
  lang_hl_map = {},
  prev_buf_by_win = {},
  last_netrw_dir = nil,
  timers_by_buf = {},
}

local function load_icons(modules)
  for _, mod in ipairs(modules) do
    local ok, tbl = pcall(require, mod)
    if ok and type(tbl) == "table" then
      return tbl
    end
  end
  return nil
end

local function setup_netrw_hl()
  local hl = {
    netrwTreeBar = { fg = "#585b70" },
    netrwDir = { fg = "#89b4fa", bold = true },
    netrwClassify = { fg = "#94e2d5" },
    netrwLink = { fg = "#cba6f7" },
    NetrwIcon_dir = { fg = "#89b4fa", bold = true },
    NetrwIcon_symlink = { fg = "#cba6f7" },
    NetrwIcon_default = { fg = "#cdd6f4" },
  }

  for group, spec in pairs(hl) do
    vim.api.nvim_set_hl(0, group, spec)
  end

  local plain_groups = {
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
  }
  for _, grp in ipairs(plain_groups) do
    vim.api.nvim_set_hl(0, grp, { link = "Normal" })
  end

  state.lang_hl_map = {}
  for lang, fg in pairs(lang_colors) do
    local hl_name = "NetrwIcon_" .. lang
    vim.api.nvim_set_hl(0, hl_name, { fg = fg })
    state.lang_hl_map[lang] = hl_name
  end
end

local function get_icon(name, is_dir, is_symlink)
  if not state.icons then
    return nil, nil
  end

  if is_symlink then
    local icon = (state.icons.tree and state.icons.tree.symlink)
      or (state.icons.files and state.icons.files.symlink)
      or ""
    return icon, "NetrwIcon_symlink"
  end

  if is_dir then
    local icon = (state.icons.tree and state.icons.tree.folder)
      or (state.icons.files and state.icons.files.folder_closed)
      or ""
    return icon, "NetrwIcon_dir"
  end

  local lower = name:lower()
  local lang_key = file_to_lang[lower]
  if not lang_key then
    local ext = vim.fn.fnamemodify(name, ":e"):lower()
    lang_key = ext_to_lang[ext]
  end

  if lang_key and state.icons.languages and state.icons.languages[lang_key] then
    return state.icons.languages[lang_key], state.lang_hl_map[lang_key] or "NetrwIcon_default"
  end

  local fallback = (state.icons.files and state.icons.files.file) or "󰈙"
  return fallback, "NetrwIcon_default"
end

local function apply_netrw_icons(buf)
  if not state.icons then return end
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

local function schedule_icons(buf)
  if not (buf and vim.api.nvim_buf_is_valid(buf)) then return end
  local existing = state.timers_by_buf[buf]
  if existing then
    existing:stop()
  end
  state.timers_by_buf[buf] = vim.defer_fn(function()
    state.timers_by_buf[buf] = nil
    apply_netrw_icons(buf)
  end, 30)
end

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
    state.last_netrw_dir = dir
  end
end

local function restore_win_buf(win, fallback_cwd)
  local prev = state.prev_buf_by_win[win]
  state.prev_buf_by_win[win] = nil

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

  state.last_netrw_dir = cwd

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
  local target_dir = (state.last_netrw_dir and vim.fn.isdirectory(state.last_netrw_dir) == 1)
    and state.last_netrw_dir
    or cwd
  local cur_win = vim.api.nvim_get_current_win()
  local cur_buf = vim.api.nvim_get_current_buf()

  if vim.bo[cur_buf].filetype == "netrw" then
    save_netrw_dir(cur_buf)
    if not restore_win_buf(cur_win, cwd) and #vim.api.nvim_list_wins() > 1 then
      vim.api.nvim_win_close(cur_win, true)
    end
    return
  end

  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if win ~= cur_win then
      local buf = vim.api.nvim_win_get_buf(win)
      if vim.bo[buf].filetype == "netrw" then
        save_netrw_dir(buf)
        state.prev_buf_by_win[win] = nil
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
        state.prev_buf_by_win[main_win] = main_buf
      end
      vim.api.nvim_set_current_win(main_win)
      vim.cmd("Explore " .. vim.fn.fnameescape(target_dir))
    else
      local winsize = tonumber(vim.g.netrw_winsize) or state.opts.winsize
      vim.cmd(("leftabove %dvsplit | Explore %s"):format(winsize, vim.fn.fnameescape(target_dir)))
    end
  else
    if is_restorable_buf(cur_buf) then
      state.prev_buf_by_win[cur_win] = cur_buf
    end
    vim.cmd("Explore " .. vim.fn.fnameescape(target_dir))
  end

  schedule_icons(vim.api.nvim_get_current_buf())
end

function M.setup(opts)
  state.opts = vim.tbl_deep_extend("force", default_opts, opts or {})
  file_to_lang = vim.tbl_extend("force", file_to_lang, state.opts.extra_file_to_lang)
  lang_colors = vim.tbl_extend("force", lang_colors, state.opts.extra_lang_colors)

  vim.g.netrw_keepdir = 0
  vim.g.netrw_banner = 0
  vim.g.netrw_altv = 1
  vim.g.netrw_liststyle = 3
  vim.g.netrw_winsize = state.opts.winsize
  vim.g.netrw_hide = 1
  vim.g.netrw_list_hide = [[\(^\|\s\s\)\zs\.\S\+]]

  state.icons = load_icons(state.opts.icon_modules)
  setup_netrw_hl()

  local group = vim.api.nvim_create_augroup("UserNetrw", { clear = true })

  vim.api.nvim_create_autocmd({ "FileType", "BufWinEnter", "TextChanged" }, {
    group = group,
    callback = function(ev)
      if vim.bo[ev.buf].filetype == "netrw" then
        schedule_icons(ev.buf)
      end
    end,
  })

  vim.api.nvim_create_autocmd("ColorScheme", {
    group = group,
    callback = function()
      setup_netrw_hl()
      local cur_buf = vim.api.nvim_get_current_buf()
      if vim.bo[cur_buf].filetype == "netrw" then
        schedule_icons(cur_buf)
      end
    end,
  })

  vim.api.nvim_create_autocmd("WinClosed", {
    group = group,
    callback = function(ev)
      local win = tonumber(ev.match)
      if win then
        state.prev_buf_by_win[win] = nil
      end
    end,
  })

  if state.opts.keymap_toggle then
    vim.keymap.set("n", state.opts.keymap_toggle, function()
      M.toggle(false)
    end, { desc = "Toggle :Ex at last dir" })
  end

  if state.opts.keymap_left then
    vim.keymap.set("n", state.opts.keymap_left, function()
      M.toggle(true)
    end, { desc = "Toggle :Lex at last dir" })
  end
end

return M
