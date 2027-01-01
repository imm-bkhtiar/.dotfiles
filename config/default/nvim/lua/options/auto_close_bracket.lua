local opts = { noremap = true, expr = true }
local angle_fts = { html = true, xml = true, jsx = true, tsx = true, vue = true, svelte = true }
local pairs_map = {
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


vim.keymap.set("i", "<BS>", function()
  if vim.fn.pumvisible() == 1 then
    return "<BS>"
  end
  local prev_ch, next_ch = surround_chars()
  if pairs_map[prev_ch] == next_ch then
    return "<C-g>u<BS><Del>"
  end
  return "<BS>"
end, { noremap = true, expr = true })

-- local function char_at_cursor()
--   local line = vim.api.nvim_get_current_line()
--   local col = vim.api.nvim_win_get_cursor(0)[2] -- 0-based byte index
--   return line:sub(col + 1, col + 1)
-- end
--
-- vim.keymap.set("i", "<", function()
--   if not angle_fts[vim.bo.filetype] or char_at_cursor() == ">" then
--     return "<"
--   end
--   return "<><C-g>U<Left>"
-- end, opts)
