require('telescope').setup({
  defaults = {
    mappings = {
      i = {
      }
    }
  },
  pickers = {
  },
  extensions = {
  },
})


vim.keymap.set('n', '<leader>pf', require('telescope.builtin').find_files)
vim.keymap.set('n', '<leader>fd', require('telescope.builtin').fd)
vim.keymap.set('n', '<leader>fh', require('telescope.builtin').help_tags)
vim.keymap.set('n', '<leader>nv', function ()
  require('telescope.builtin').find_files {
    cwd = vim.fn.stdpath("config")
  }
end)
vim.keymap.set("n", "<leader>fb", function()
  require("telescope.builtin").buffers({
    sort_mru = true,
    ignore_current_buffer = true,
  })
end, { desc = "Cari dan pindah buffer" })
