local last_synced_cwd = nil

vim.api.nvim_create_autocmd({ "BufEnter", "TermEnter", "TermLeave" }, {
  pattern = "term://*",
  callback = function(args)
    -- Lewati terminal tab bawah (indeks run/build)
    if vim.b[args.buf].term_role == "bottom" then
      return
    end

    local pid = vim.b[args.buf].terminal_job_pid
    if not pid then return end

    local cwd = vim.fn.resolve("/proc/" .. pid .. "/cwd")
    if vim.fn.isdirectory(cwd) ~= 1 then return end

    local prev_cwd = vim.fn.getcwd(-1, -1)
    if prev_cwd ~= cwd then
      vim.cmd("cd " .. vim.fn.fnameescape(cwd))
    end

    if cwd == last_synced_cwd then
      return
    end
    last_synced_cwd = cwd

    local origin_win = vim.api.nvim_get_current_win()
    vim.schedule(function()
      local ok_cmd, cmd = pcall(require, "neo-tree.command")
      if not ok_cmd then return end

      local has_neotree = false
      for _, win in ipairs(vim.api.nvim_list_wins()) do
        local buf = vim.api.nvim_win_get_buf(win)
        if vim.bo[buf].filetype == "neo-tree" then
          has_neotree = true
          break
        end
      end

      if not has_neotree then return end

      pcall(cmd.execute, {
        action = "show",
        source = "filesystem",
        position = "left",
        dir = cwd,
      })

      if vim.api.nvim_win_is_valid(origin_win) then
        vim.api.nvim_set_current_win(origin_win)
      end
    end)
  end,
})
