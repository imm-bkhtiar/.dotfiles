local M = {}

local default_pairs = {
  ["("] = ")",
  ["{"] = "}",
  ["["] = "]",
  ['"'] = '"',
  ["'"] = "'",
  ["`"] = "`",
}

local function surround_chars()
  local line = vim.api.nvim_get_current_line()
  local col = vim.api.nvim_win_get_cursor(0)[2] -- 0-based byte index
  local prev_ch = col > 0 and line:sub(col, col) or ""
  local next_ch = line:sub(col + 1, col + 1)
  return prev_ch, next_ch
end

function M.setup(opts)
  opts = opts or {}
  local pairs_map = opts.pairs or default_pairs
  local keymap_opts = { noremap = true, expr = true, replace_keycodes = true }

  for open_ch, close_ch in pairs(pairs_map) do
    local is_quote = open_ch == close_ch

    vim.keymap.set("i", open_ch, function()
      local _, next_ch = surround_chars()
      if next_ch == close_ch then
        return is_quote and "<C-g>U<Right>" or open_ch
      end
      return open_ch .. close_ch .. "<C-g>U<Left>"
    end, vim.tbl_extend("force", keymap_opts, { desc = "Auto-close " .. open_ch .. close_ch }))
  end

  vim.keymap.set("i", "<BS>", function()
    if vim.fn.pumvisible() == 1 then
      return "<BS>"
    end
    local prev_ch, next_ch = surround_chars()
    if prev_ch ~= "" and pairs_map[prev_ch] == next_ch then
      return "<C-g>u<BS><Del>"
    end
    return "<BS>"
  end, vim.tbl_extend("force", keymap_opts, { desc = "Delete empty pair" }))
end

return M
