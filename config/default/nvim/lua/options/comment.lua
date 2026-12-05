-- Deteksi ekstensi .yuck dan atur format komentarnya
--

vim.keymap.set("n", "<leader>/", "gcc", { remap = true, desc = "Toggle comment line" })
vim.keymap.set("x", "<leader>/", "gc", { remap = true, desc = "Toggle comment selection" })

vim.filetype.add({
  extension = {
    yuck = "yuck",
  },
})

vim.api.nvim_create_autocmd("FileType", {
  pattern = "yuck",
  callback = function()
    vim.bo.commentstring = ";; %s"
  end,
})
