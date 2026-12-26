local M = {
  win = nil,
  bufs = {},   -- daftar buffer terminal berindeks: { buf1, buf2, ... }
  active = 1,  -- indeks tab aktif (1-based)
}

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

local function setup_bottom_term_hl()
  -- Background solid untuk area terminal (sesuaikan warna dengan tema kamu)
  vim.api.nvim_set_hl(0, "BottomTermBg", { bg = "#11111b" })
  vim.api.nvim_set_hl(0, "BottomTermTabActive", { bold = true, underline = true, bg = "#11111b" })
  vim.api.nvim_set_hl(0, "BottomTermTabInactive", { fg = "#7f849c", bg = "#11111b" })
  vim.api.nvim_set_hl(0, "BottomTermSep", { fg = "#45475a", bg = "#11111b" })
  vim.api.nvim_set_hl(0, "BottomTermFill", { bg = "#11111b" })
end
setup_bottom_term_hl()

local function update_winbar()
  if not (M.win and vim.api.nvim_win_is_valid(M.win)) then return end
  local bufs = valid_bufs()
  local items = {}

  for i = 1, #bufs do
    if i == M.active then
      table.insert(items, "%#BottomTermTabActive# " .. i .. " ")
    else
      table.insert(items, "%#BottomTermTabInactive# " .. i .. " ")
    end
  end

  table.insert(items, "%#BottomTermTabInactive# +new ")

  local sep = "%#BottomTermSep#│"
  vim.wo[M.win].winbar = table.concat(items, sep) .. "%#BottomTermFill#"
end

local function ensure_win()
  if M.win and vim.api.nvim_win_is_valid(M.win) then
    vim.api.nvim_set_current_win(M.win)
    return M.win
  end
  local height = math.max(8, math.floor(vim.o.lines * 0.3))
  vim.cmd("botright " .. height .. "split")
  M.win = vim.api.nvim_get_current_win()
  vim.wo[M.win].number = false
  vim.wo[M.win].relativenumber = false
  vim.wo[M.win].signcolumn = "no"

  -- Paksa window terminal punya background solid sendiri
  vim.wo[M.win].winhighlight = table.concat({
    "Normal:BottomTermBg",
    "NormalNC:BottomTermBg",
    "EndOfBuffer:BottomTermBg",
    "WinBar:BottomTermFill",
    "WinBarNC:BottomTermFill",
  }, ",")

  return M.win
end
local function create_term_tab()
  local win = ensure_win()
  vim.cmd("terminal")
  local buf = vim.api.nvim_get_current_buf()

  -- Penanda pembeda: TIDAK ikut auto-cd multiplexer
  vim.b[buf].term_role = "bottom"
  vim.bo[buf].bufhidden = "hide"

  table.insert(M.bufs, buf)
  M.active = #M.bufs
  vim.api.nvim_win_set_buf(win, buf)
  update_winbar()
  vim.cmd("startinsert")
end

local function switch_term_tab(idx)
  local bufs = valid_bufs()
  if #bufs == 0 then
    create_term_tab()
    return
  end
  idx = ((idx - 1) % #bufs) + 1
  M.active = idx
  local win = ensure_win()
  vim.api.nvim_win_set_buf(win, bufs[M.active])
  update_winbar()
  vim.cmd("startinsert")
end

local function toggle_bottom_term()
  if M.win and vim.api.nvim_win_is_valid(M.win) then
    vim.api.nvim_win_close(M.win, false)
    M.win = nil
    return
  end
  local bufs = valid_bufs()
  if #bufs == 0 then
    create_term_tab()
  else
    switch_term_tab(M.active)
  end
end

-- Keymaps
vim.keymap.set({ "n", "t" }, "<C-`>", toggle_bottom_term, { desc = "Toggle bottom terminal" })
vim.keymap.set({ "n", "t" }, "<leader>tn", create_term_tab, { desc = "New bottom terminal tab" })
vim.keymap.set({ "n", "t" }, "<leader>t]", function() switch_term_tab(M.active + 1) end, { desc = "Next bottom terminal tab" })
vim.keymap.set({ "n", "t" }, "<leader>t[", function() switch_term_tab(M.active - 1) end, { desc = "Prev bottom terminal tab" })

-- Loncat langsung ke tab indeks 1..5
for i = 1, 5 do
  vim.keymap.set({ "n", "t" }, "<leader>t" .. i, function() switch_term_tab(i) end, { desc = "Bottom terminal " .. i })
end

vim.api.nvim_create_autocmd("TermClose", {
  callback = function(ev)
    local closed_buf = ev.buf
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
        local target_win = (M.win and vim.api.nvim_win_is_valid(M.win)) and M.win or ensure_win()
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

local function find_editor_win()
  local cur_tab = vim.api.nvim_get_current_tabpage()
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(cur_tab)) do
    local cfg = vim.api.nvim_win_get_config(win)
    if win ~= M.win and cfg.relative == "" then
      local buf = vim.api.nvim_win_get_buf(win)
      if vim.bo[buf].buftype == "" and vim.b[buf].term_role ~= "bottom" then
        return win
      end
    end
  end
  return nil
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
  local main_win = find_editor_win()

  -- Jika tidak ada window lain selain bottom terminal, buat split di atasnya
  if not main_win or main_win == origin_win or main_win == M.win then
    vim.api.nvim_set_current_win(origin_win)
    vim.cmd("aboveleft split")
    main_win = vim.api.nvim_get_current_win()
  end

  vim.api.nvim_set_current_win(main_win)
  -- Bersihkan winhighlight sisa terminal sebelum buka file
  vim.wo[main_win].winhighlight = ""
  vim.wo[main_win].winbar = ""
  vim.cmd("edit " .. vim.fn.fnameescape(resolved))
end

-- Pasang khusus untuk buffer bottom terminal
vim.api.nvim_create_autocmd("TermOpen", {
  callback = function(ev)
    vim.schedule(function()
      if not vim.api.nvim_buf_is_valid(ev.buf) then return end
      if vim.b[ev.buf].term_role ~= "bottom" then return end

      vim.keymap.set("n", "gf", open_cfile_in_main, {
        buffer = ev.buf,
        silent = true,
        desc = "Open file under cursor in main editor window",
      })
    end)
  end,
})
