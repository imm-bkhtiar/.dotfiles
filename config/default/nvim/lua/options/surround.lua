local M = {}

local pairs_map = {
  ["("] = ")",
  ["{"] = "}",
  ["["] = "]",
  ["<"] = ">",
  ['"'] = '"',
  ["'"] = "'",
  ["`"] = "`",
}

local function get_visual_range()
  local mode = vim.fn.visualmode()
  local s_pos = vim.fn.getpos("'<")
  local e_pos = vim.fn.getpos("'>")

  local start_row = s_pos[2] - 1
  local start_col = s_pos[3] - 1
  local end_row = e_pos[2] - 1
  local end_col = e_pos[3]

  if mode == "V" then
    local end_line = vim.api.nvim_buf_get_lines(0, end_row, end_row + 1, false)[1] or ""
    return "V", start_row, 0, end_row, #end_line
  end

  return "v", start_row, start_col, end_row, end_col
end

local function is_wrapped_pair(first_line, last_line)
  if #first_line == 0 or #last_line == 0 then
    return false
  end
  local first_ch = first_line:sub(1, 1)
  local last_ch = last_line:sub(-1)
  return pairs_map[first_ch] == last_ch
end

local function surround_selection(open_ch, close_ch)
  local mode, sr, sc, er, ec = get_visual_range()
  local lines = vim.api.nvim_buf_get_text(0, sr, sc, er, ec, {})
  if #lines == 0 then
    return
  end

  -- Cek apakah selection sudah dibungkus pasangan yang valid
  local already_wrapped = false
  if #lines == 1 then
    -- Minimal 2 karakter (misal "") biar nggak salah ganti kalau cuma 1 huruf
    already_wrapped = #lines[1] >= 2 and is_wrapped_pair(lines[1], lines[1])
  else
    already_wrapped = is_wrapped_pair(lines[1], lines[#lines])
  end

  if already_wrapped then
    -- Ganti pasangan lama dengan yang baru
    if #lines == 1 then
      lines[1] = open_ch .. lines[1]:sub(2, -2) .. close_ch
    else
      lines[1] = open_ch .. lines[1]:sub(2)
      lines[#lines] = lines[#lines]:sub(1, -2) .. close_ch
    end
  else
    -- Bungkus (tumpuk) seperti biasa
    if #lines == 1 then
      lines[1] = open_ch .. lines[1] .. close_ch
    else
      lines[1] = open_ch .. lines[1]
      lines[#lines] = lines[#lines] .. close_ch
    end
  end

  vim.api.nvim_buf_set_text(0, sr, sc, er, ec, lines)
end

function M.setup(opts)
  opts = opts or {}
  local map = opts.pairs or pairs_map
  local prefix = opts.prefix or "" -- kosong/nil = tombol langsung; misal "s" atau "gs" = pakai prefix

  for open_ch, close_ch in pairs(map) do
    local lhs = prefix .. open_ch
    vim.keymap.set("x", lhs, function()
      local esc = vim.api.nvim_replace_termcodes("<Esc>", true, false, true)
      vim.api.nvim_feedkeys(esc, "nx", false)
      vim.schedule(function()
        surround_selection(open_ch, close_ch)
      end)
    end, { noremap = true, silent = true, desc = "Surround/replace selection with " .. open_ch .. close_ch })
  end
end

return M
