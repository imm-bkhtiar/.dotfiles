local M = {}

local function editor_buf_count()
  local count = 0
  for _, b in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_valid(b)
      and vim.bo[b].buflisted
      and vim.bo[b].buftype == ""
      and vim.api.nvim_buf_get_name(b) ~= "" -- skip semua [No Name]
      and vim.bo[b].filetype ~= "netrw"
      and vim.bo[b].filetype ~= "neo-tree"
      and vim.b[b].term_role ~= "bottom"
      and vim.b[b].term_role ~= "main"
    then
      count = count + 1
    end
  end
  return count
end

function M.winbar()
  local total = editor_buf_count()
  local buf = vim.api.nvim_get_current_buf()
  local bt = vim.bo[buf].buftype
  local ft = vim.bo[buf].filetype

  if bt == "terminal" or ft == "neo-tree" or ft == "netrw" then
    return ""
  end

  local mod = vim.bo[buf].modified and " [+]" or ""
  local name = vim.api.nvim_buf_get_name(buf)
  if name == "" then
    return string.format("  [%d] %%#Comment#[No Name]%%*%s", total, mod)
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

  return string.format("  [%d] %s%s", total, display, mod)
end

local group = vim.api.nvim_create_augroup("CustomWinbarStatusline", { clear = true })

vim.api.nvim_create_autocmd({ "BufEnter", "BufWinEnter", "WinEnter" }, {
  group = group,
  callback = function()
    local buf = vim.api.nvim_get_current_buf()
    local bt = vim.bo[buf].buftype
    local ft = vim.bo[buf].filetype
    local cfg = vim.api.nvim_win_get_config(0)

    if cfg.relative ~= "" or bt == "terminal" or ft == "neo-tree" or ft == "netrw" then
      return
    end
    vim.wo.winbar = "%!v:lua.require('options.winbar').winbar()"
  end,
})

return M
