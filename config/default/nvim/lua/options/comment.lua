local M = {}

function M.setup(opts)
  opts = opts or {}

  vim.keymap.set("n", "<leader>/", "gcc", { remap = true, desc = "Toggle comment line" })
  vim.keymap.set("x", "<leader>/", "gc", { remap = true, desc = "Toggle comment selection" })

  vim.filetype.add({
    extension = {
      yuck = "yuck",
    },
  })

  local commentstrings = vim.tbl_extend("force", {
    yuck = ";; %s",
  }, opts.commentstrings or {})

  local group = vim.api.nvim_create_augroup("UserCommentStrings", { clear = true })
  vim.api.nvim_create_autocmd("FileType", {
    group = group,
    pattern = vim.tbl_keys(commentstrings),
    callback = function(ev)
      vim.bo[ev.buf].commentstring = commentstrings[ev.match]
    end,
  })
end

return M
