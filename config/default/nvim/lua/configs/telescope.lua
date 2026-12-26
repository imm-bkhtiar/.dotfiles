require('telescope').setup({
  defaults = {
    mappings = {
      i = {
      },
    },
  },
  pickers = {},
  extensions = {},
})

local function find_target_win_for_buffer()
  local cur_win = vim.api.nvim_get_current_win()
  local cur_buf = vim.api.nvim_get_current_buf()
  if vim.bo[cur_buf].buftype ~= "terminal" and vim.b[cur_buf].term_role ~= "bottom" then
    return cur_win
  end

  local cur_tab = vim.api.nvim_get_current_tabpage()
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(cur_tab)) do
    local cfg = vim.api.nvim_win_get_config(win)
    if cfg.relative == "" then
      local buf = vim.api.nvim_win_get_buf(win)
      if vim.bo[buf].buftype ~= "terminal" and vim.b[buf].term_role ~= "bottom" then
        return win
      end
    end
  end

  return cur_win
end

local function telescope_editor_buffers()
  local pickers = require("telescope.pickers")
  local finders = require("telescope.finders")
  local conf = require("telescope.config").values
  local actions = require("telescope.actions")
  local action_state = require("telescope.actions.state")
  local previewers = require("telescope.previewers")

  local bufs = {}
  for _, info in ipairs(vim.fn.getbufinfo({ buflisted = 1 })) do
    local b = info.bufnr
    if vim.api.nvim_buf_is_valid(b) then
      local is_term = vim.bo[b].buftype == "terminal" or vim.b[b].term_role == "bottom"
      if not is_term then
        table.insert(bufs, { bufnr = b })
      end
    end
  end

  pickers.new({}, {
    prompt_title = "Editor Buffers",
    finder = finders.new_table({
      results = bufs,
      entry_maker = function(entry)
        local name = vim.api.nvim_buf_get_name(entry.bufnr)
        local display = name ~= "" and vim.fn.fnamemodify(name, ":~:.") or "[No Name]"
        return {
          value = entry.bufnr,
          bufnr = entry.bufnr,
          filename = name ~= "" and name or nil,
          ordinal = display,
          display = string.format("%d: %s", entry.bufnr, display),
        }
      end,
    }),
    sorter = conf.generic_sorter({}),
    previewer = previewers.new_buffer_previewer({
      define_preview = function(self, entry)
        local buf = entry.bufnr
        if not buf or not vim.api.nvim_buf_is_valid(buf) then return end

        local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
        vim.api.nvim_buf_set_lines(self.state.bufnr, 0, -1, false, lines)

        local ft = vim.bo[buf].filetype
        if ft ~= "" then
          pcall(function()
            vim.bo[self.state.bufnr].filetype = ft
          end)
        end
      end,
    }),
    attach_mappings = function(prompt_bufnr)
      actions.select_default:replace(function()
        local selection = action_state.get_selected_entry()
        actions.close(prompt_bufnr)
        local target_buf = selection and (selection.bufnr or selection.value)
        if target_buf and vim.api.nvim_buf_is_valid(target_buf) then
          local target_win = find_target_win_for_buffer()
          vim.api.nvim_set_current_win(target_win)
          vim.api.nvim_set_current_buf(target_buf)
        end
      end)
      return true
    end,
  }):find()
end

local builtin = require("telescope.builtin")

vim.keymap.set('n', '<leader>ff', builtin.find_files, { desc = "Telescope find files" })
vim.keymap.set('n', '<leader>fh', builtin.help_tags, { desc = "Telescope help tags" })
vim.keymap.set('n', '<leader>nv', function()
  builtin.find_files({
    cwd = vim.fn.stdpath("config"),
  })
end, { desc = "Telescope nvim config" })
vim.keymap.set("n", "<leader>fb", telescope_editor_buffers, { desc = "Telescope buffers (no terminal)" })
