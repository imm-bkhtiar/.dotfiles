local M = {
  win = nil,            -- daftar/handle window bottom terminal aktif
  bufs = {},            -- daftar buffer bottom terminal berindeks
  active = 1,           -- indeks tab aktif (1-based)
  main_buf = nil,       -- satu-satunya main terminal untuk navigasi
  auto_startup = false, -- on/off peluncuran main terminal saat `nvim .`
}

local default_opts = {
  auto_startup = false,
  bottom_height_ratio = 0.3,
  bottom_min_height = 8,
  max_tabs = 5,
  netrw_module = "options.netrw",
  sidebar_filetypes = {
    netrw = true,
    ["neo-tree"] = true,
    NvimTree = true,
    oil = true,
    fern = true,
    undotree = true,
    Trouble = true,
  },
  colors = {
    bg = "#11111b",
    tab_inactive_fg = "#7f849c",
    sep_fg = "#45475a",
  },
  keymaps = {
    toggle_bottom = "<C-`>",
    main_term = "<leader>tm",
    next_buf = "<S-l>",
    prev_buf = "<S-h>",
  },
}

local state = {
  opts = vim.deepcopy(default_opts),
  did_startup_term = false,
  last_synced_cwd = nil,
  setup_done = false,
}

-- ============================================================================
-- 1. Helper peran buffer & filter editor
-- ============================================================================
local function is_unnamed_empty_buf(b)
  if not vim.api.nvim_buf_is_valid(b) then return false end
  if vim.bo[b].buftype ~= "" then return false end
  if vim.api.nvim_buf_get_name(b) ~= "" then return false end
  if vim.bo[b].modified then return false end
  local lines = vim.api.nvim_buf_get_lines(b, 0, -1, false)
  return #lines == 1 and lines[1] == ""
end

local function is_sidebar_buf(buf)
  if not (buf and vim.api.nvim_buf_is_valid(buf)) then return false end
  local ft = vim.bo[buf].filetype
  if state.opts.sidebar_filetypes[ft] then return true end
  return vim.bo[buf].buftype == "prompt"
end

local function is_editor_buf(b)
  return vim.api.nvim_buf_is_valid(b)
    and vim.bo[b].buflisted
    and vim.bo[b].buftype == ""
    and not state.opts.sidebar_filetypes[vim.bo[b].filetype]
    and vim.b[b].term_role ~= "bottom"
    and vim.b[b].term_role ~= "main"
    and not is_unnamed_empty_buf(b)
end

local function find_editor_win(exclude_win)
  local cur_tab = vim.api.nvim_get_current_tabpage()
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(cur_tab)) do
    local cfg = vim.api.nvim_win_get_config(win)
    if win ~= exclude_win and win ~= M.win and cfg.relative == "" then
      local buf = vim.api.nvim_win_get_buf(win)
      if not is_sidebar_buf(buf) and vim.b[buf].term_role ~= "bottom" then
        return win
      end
    end
  end
  return nil
end

-- ============================================================================
-- 2. Highlight & winbar bottom terminal (background solid)
-- ============================================================================
local function setup_bottom_term_hl()
  local c = state.opts.colors
  local hl = {
    BottomTermBg = { bg = c.bg },
    BottomTermTabActive = { bold = true, underline = true, bg = c.bg },
    BottomTermTabInactive = { fg = c.tab_inactive_fg, bg = c.bg },
    BottomTermSep = { fg = c.sep_fg, bg = c.bg },
    BottomTermFill = { bg = c.bg },
  }
  for group, spec in pairs(hl) do
    vim.api.nvim_set_hl(0, group, spec)
  end
end

local function valid_bufs()
  local alive = {}
  for _, b in ipairs(M.bufs) do
    if vim.api.nvim_buf_is_valid(b) then
      table.insert(alive, b)
    end
  end
  M.bufs = alive
  if #M.bufs == 0 then
    M.active = 1
  elseif M.active > #M.bufs then
    M.active = #M.bufs
  end
  return M.bufs
end

local function update_winbar()
  if not (M.win and vim.api.nvim_win_is_valid(M.win)) then return end
  local bufs = valid_bufs()
  local items = {}

  for i = 1, #bufs do
    local hl = (i == M.active) and "BottomTermTabActive" or "BottomTermTabInactive"
    table.insert(items, "%#" .. hl .. "# " .. i .. " ")
  end

  table.insert(items, "%#BottomTermTabInactive# +new ")
  local sep = "%#BottomTermSep#│"
  vim.wo[M.win].winbar = table.concat(items, sep) .. "%#BottomTermFill#"
end

local function ensure_bottom_win()
  if M.win and vim.api.nvim_win_is_valid(M.win) then
    vim.api.nvim_set_current_win(M.win)
    return M.win
  end

  local cur_win = vim.api.nvim_get_current_win()
  local target_win = cur_win
  if is_sidebar_buf(vim.api.nvim_win_get_buf(cur_win)) or cur_win == M.win then
    target_win = find_editor_win(M.win)
  end

  if target_win and vim.api.nvim_win_is_valid(target_win) then
    vim.api.nvim_set_current_win(target_win)
  end

  local height = math.max(
    state.opts.bottom_min_height,
    math.floor(vim.o.lines * state.opts.bottom_height_ratio)
  )
  vim.cmd("belowright " .. height .. "split")
  M.win = vim.api.nvim_get_current_win()
  vim.wo[M.win].number = false
  vim.wo[M.win].relativenumber = false
  vim.wo[M.win].signcolumn = "no"
  vim.wo[M.win].winfixheight = true
  vim.wo[M.win].winhighlight = table.concat({
    "Normal:BottomTermBg",
    "NormalNC:BottomTermBg",
    "EndOfBuffer:BottomTermBg",
    "WinBar:BottomTermFill",
    "WinBarNC:BottomTermFill",
  }, ",")

  return M.win
end

-- ============================================================================
-- 3. Bottom terminal tabs, toggle & gf ke main editor window
-- ============================================================================
local function bind_bottom_term_keymaps(buf)
  local opts = { buffer = buf, silent = true }

  vim.keymap.set({ "n", "t" }, "<C-t>n", function()
    M.create_tab()
  end, vim.tbl_extend("force", opts, { desc = "New bottom terminal tab" }))

  vim.keymap.set({ "n", "t" }, "<C-t>]", function()
    M.switch_tab(M.active + 1)
  end, vim.tbl_extend("force", opts, { desc = "Next bottom terminal tab" }))

  vim.keymap.set({ "n", "t" }, "<C-t>[", function()
    M.switch_tab(M.active - 1)
  end, vim.tbl_extend("force", opts, { desc = "Prev bottom terminal tab" }))

  for i = 1, state.opts.max_tabs do
    vim.keymap.set({ "n", "t" }, "<C-t>" .. i, function()
      M.switch_tab(i)
    end, vim.tbl_extend("force", opts, { desc = "Bottom terminal " .. i }))
  end
end

function M.create_tab()
  local win = ensure_bottom_win()
  vim.cmd("terminal")
  local buf = vim.api.nvim_get_current_buf()

  vim.b[buf].term_role = "bottom"
  vim.bo[buf].bufhidden = "hide"
  vim.bo[buf].buflisted = false

  table.insert(M.bufs, buf)
  M.active = #M.bufs
  vim.api.nvim_win_set_buf(win, buf)
  bind_bottom_term_keymaps(buf)
  update_winbar()
  vim.cmd("startinsert")
end

function M.switch_tab(idx)
  local bufs = valid_bufs()
  if #bufs == 0 then
    M.create_tab()
    return
  end

  idx = ((idx - 1) % #bufs) + 1
  M.active = idx
  local win = ensure_bottom_win()
  vim.api.nvim_win_set_buf(win, bufs[M.active])
  bind_bottom_term_keymaps(bufs[M.active])
  update_winbar()
  vim.cmd("startinsert")
end

function M.toggle_bottom()
  if M.win and vim.api.nvim_win_is_valid(M.win) then
    vim.api.nvim_win_close(M.win, false)
    M.win = nil
    return
  end

  local bufs = valid_bufs()
  if #bufs == 0 then
    M.create_tab()
  else
    M.switch_tab(M.active)
  end
end

local function open_cfile_in_main()
  local target = vim.fn.expand("<cfile>")
  if target == "" then return end

  local resolved = target
  if vim.fn.filereadable(resolved) == 0 and vim.b.terminal_job_pid then
    local term_cwd = vim.fn.resolve("/proc/" .. vim.b.terminal_job_pid .. "/cwd")
    local candidate = term_cwd .. "/" .. target
    if vim.fn.filereadable(candidate) == 1 then
      resolved = candidate
    end
  end

  local origin_win = vim.api.nvim_get_current_win()
  local main_win = find_editor_win(origin_win)

  if not main_win or main_win == M.win then
    vim.api.nvim_set_current_win(origin_win)
    vim.cmd("aboveleft split")
    main_win = vim.api.nvim_get_current_win()
  end

  vim.api.nvim_set_current_win(main_win)
  vim.wo[main_win].winhighlight = ""
  vim.wo[main_win].winbar = ""
  vim.cmd("edit " .. vim.fn.fnameescape(resolved))
end

-- ============================================================================
-- 4. Single main terminal untuk navigasi (tanpa menumpuk :term)
-- ============================================================================
function M.is_auto_startup()
  if vim.g.term_auto_startup ~= nil then
    return vim.g.term_auto_startup == true or vim.g.term_auto_startup == 1
  end
  local env = vim.env.NVIM_AUTO_TERM
  if env == "0" or env == "false" or env == "off" then
    return false
  end
  if env == "1" or env == "true" or env == "on" then
    return true
  end
  return M.auto_startup == true
end

function M.set_auto_startup(enabled)
  M.auto_startup = enabled == true
  vim.g.term_auto_startup = M.auto_startup
  vim.notify("MainTerm startup: " .. (M.auto_startup and "ON" or "OFF"), vim.log.levels.INFO)
end

function M.open_main_term(cwd)
  if cwd and vim.fn.isdirectory(cwd) == 1 then
    pcall(vim.cmd, "cd " .. vim.fn.fnameescape(cwd))
  end

  if M.main_buf and vim.api.nvim_buf_is_valid(M.main_buf) and vim.bo[M.main_buf].buftype == "terminal" then
    local cur_win = vim.api.nvim_get_current_win()
    if cur_win == M.win then
      local editor_win = find_editor_win(M.win)
      if editor_win then
        vim.api.nvim_set_current_win(editor_win)
      end
    end
    vim.api.nvim_set_current_buf(M.main_buf)
    vim.cmd("startinsert")
    return M.main_buf
  end

  local ok = pcall(vim.cmd, "terminal")
  if not ok then return nil end

  local buf = vim.api.nvim_get_current_buf()
  vim.b[buf].term_role = "main"
  vim.bo[buf].buflisted = false
  M.main_buf = buf
  vim.cmd("startinsert")
  return buf
end

-- ============================================================================
-- 5. Cycle buffer editor saja (skip no-name kosong, main/bottom, sidebar)
-- ============================================================================
function M.cycle_editor_buf(dir)
  local cur = vim.api.nvim_get_current_buf()
  local bufs = {}

  for _, b in ipairs(vim.api.nvim_list_bufs()) do
    if is_editor_buf(b) then
      table.insert(bufs, b)
    end
  end

  if #bufs == 0 then return end

  local cur_idx = nil
  for i, b in ipairs(bufs) do
    if b == cur then
      cur_idx = i
      break
    end
  end

  local next_idx = cur_idx and (((cur_idx - 1 + dir) % #bufs) + 1) or ((dir >= 0) and 1 or #bufs)
  vim.api.nvim_set_current_buf(bufs[next_idx])
end

-- ============================================================================
-- 6. Quit validation & setup
-- ============================================================================
local function has_running_bottom_term()
  for _, b in ipairs(M.bufs) do
    if vim.api.nvim_buf_is_valid(b) and vim.bo[b].buftype == "terminal" then
      local job_id = vim.b[b].terminal_job_id
      if job_id and job_id > 0 and vim.fn.jobwait({ job_id }, 0)[1] == -1 then
        return true
      end
    end
  end
  return false
end

local function close_term_buf(b)
  if not (b and vim.api.nvim_buf_is_valid(b)) then return end
  if vim.bo[b].buftype == "terminal" then
    local job_id = vim.b[b].terminal_job_id
    if job_id and job_id > 0 and vim.fn.jobwait({ job_id }, 0)[1] == -1 then
      pcall(vim.fn.jobstop, job_id)
    end
  end
  pcall(vim.api.nvim_buf_delete, b, { force = true })
end

function M.quit(cmd)
  if has_running_bottom_term() then
    vim.notify("terminal still running", vim.log.levels.WARN)
    return
  end

  if M.main_buf then
    close_term_buf(M.main_buf)
    M.main_buf = nil
  end
  for _, b in ipairs(M.bufs) do
    close_term_buf(b)
  end
  M.bufs = {}
  M.active = 1
  M.win = nil

  vim.cmd(cmd)
end

function M.setup(opts)
  state.opts = vim.tbl_deep_extend("force", default_opts, opts or {})
  M.auto_startup = state.opts.auto_startup == true

  setup_bottom_term_hl()

  local group = vim.api.nvim_create_augroup("TermWorkflowMux", { clear = true })

  vim.api.nvim_create_autocmd("VimEnter", {
    group = group,
    callback = function()
      if state.did_startup_term or not M.is_auto_startup() then return end

      local arg = vim.fn.argv(0)
      if arg == "" then return end

      local full = vim.fn.fnamemodify(arg, ":p")
      if vim.fn.isdirectory(full) ~= 1 then return end

      vim.defer_fn(function()
        if state.did_startup_term or not M.is_auto_startup() then return end
        state.did_startup_term = true

        local cur_win = vim.api.nvim_get_current_win()
        local cur_buf = vim.api.nvim_get_current_buf()
        if vim.bo[cur_buf].filetype == "neo-tree" then
          local target = find_editor_win(cur_win)
          if target then
            vim.api.nvim_set_current_win(target)
          else
            pcall(vim.cmd, "rightbelow vsplit")
          end
        end

        pcall(M.open_main_term, full)
      end, 120)
    end,
  })

  vim.api.nvim_create_autocmd({ "BufEnter", "TermEnter", "TermLeave" }, {
    group = group,
    pattern = "term://*",
    callback = function(args)
      if vim.b[args.buf].term_role ~= "main" then return end

      local pid = vim.b[args.buf].terminal_job_pid
      if not pid then return end

      local cwd = vim.fn.resolve("/proc/" .. pid .. "/cwd")
      if vim.fn.isdirectory(cwd) ~= 1 then return end

      if vim.fn.getcwd(-1, -1) ~= cwd then
        pcall(vim.cmd, "cd " .. vim.fn.fnameescape(cwd))
      end

      if cwd == state.last_synced_cwd then return end
      state.last_synced_cwd = cwd

      vim.schedule(function()
        local cur_buf = vim.api.nvim_get_current_buf()
        if not vim.api.nvim_buf_is_valid(cur_buf) then return end
        if vim.bo[cur_buf].filetype == "neo-tree" then return end

        local ok, netrw = pcall(require, state.opts.netrw_module)
        if ok and type(netrw) == "table" and netrw.sync_to_cwd then
          pcall(netrw.sync_to_cwd, cwd)
        end
      end)
    end,
  })

  vim.api.nvim_create_autocmd("TermOpen", {
    group = group,
    callback = function(ev)
      vim.schedule(function()
        if not vim.api.nvim_buf_is_valid(ev.buf) then return end
        if vim.b[ev.buf].term_role ~= "bottom" then return end

        bind_bottom_term_keymaps(ev.buf)
        vim.keymap.set("n", "gf", open_cfile_in_main, {
          buffer = ev.buf,
          silent = true,
          desc = "Open file under cursor in main editor window",
        })
      end)
    end,
  })

  vim.api.nvim_create_autocmd("TermClose", {
    group = group,
    callback = function(ev)
      local closed_buf = ev.buf

      if closed_buf == M.main_buf then
        M.main_buf = nil
        return
      end

      local found_idx = nil
      for i, b in ipairs(M.bufs) do
        if b == closed_buf then
          found_idx = i
          break
        end
      end
      if not found_idx then return end

      table.remove(M.bufs, found_idx)
      local bufs = valid_bufs()

      if found_idx < M.active then
        M.active = M.active - 1
      elseif M.active > #bufs then
        M.active = math.max(1, #bufs)
      end

      vim.schedule(function()
        local alive = valid_bufs()
        if #alive > 0 then
          local target_win = (M.win and vim.api.nvim_win_is_valid(M.win)) and M.win or ensure_bottom_win()
          vim.api.nvim_win_set_buf(target_win, alive[M.active])
          update_winbar()
        else
          if M.win and vim.api.nvim_win_is_valid(M.win) then
            pcall(vim.api.nvim_win_close, M.win, true)
          end
          M.win = nil
        end

        if vim.api.nvim_buf_is_valid(closed_buf) then
          pcall(vim.api.nvim_buf_delete, closed_buf, { force = true })
        end
      end)
    end,
  })

  vim.api.nvim_create_autocmd("ColorScheme", {
    group = group,
    callback = setup_bottom_term_hl,
  })

  if not state.setup_done then
    state.setup_done = true

    vim.api.nvim_create_user_command("MainTerm", function()
      M.open_main_term(vim.fn.getcwd(-1, -1))
    end, { desc = "Jump to the single main terminal" })

    vim.api.nvim_create_user_command("MainTermAuto", function(cmd_opts)
      local arg = (cmd_opts.args or ""):lower()
      if arg == "" or arg == "toggle" then
        M.set_auto_startup(not M.is_auto_startup())
      elseif arg == "on" or arg == "true" or arg == "1" then
        M.set_auto_startup(true)
      elseif arg == "off" or arg == "false" or arg == "0" then
        M.set_auto_startup(false)
      else
        vim.notify("Usage: :MainTermAuto [on|off|toggle]", vim.log.levels.WARN)
      end
    end, {
      nargs = "?",
      complete = function() return { "on", "off", "toggle" } end,
      desc = "Toggle or set auto-launch of main terminal on nvim .",
    })

    vim.cmd([[cnoreabbrev <expr> term (getcmdtype() == ':' && getcmdline() ==# 'term') ? 'MainTerm' : 'term']])
  end

  local km = state.opts.keymaps
  if km.toggle_bottom then
    vim.keymap.set({ "n", "t" }, km.toggle_bottom, M.toggle_bottom, { desc = "Toggle bottom terminal" })
  end
  if km.main_term then
    vim.keymap.set("n", km.main_term, function()
      M.open_main_term(vim.fn.getcwd(-1, -1))
    end, { desc = "Jump to main terminal" })
  end
  if km.next_buf then
    vim.keymap.set("n", km.next_buf, function()
      M.cycle_editor_buf(1)
    end, { silent = true, desc = "Next editor buffer (skip empty [No Name])" })
  end
  if km.prev_buf then
    vim.keymap.set("n", km.prev_buf, function()
      M.cycle_editor_buf(-1)
    end, { silent = true, desc = "Prev editor buffer (skip empty [No Name])" })
  end
end

return M
