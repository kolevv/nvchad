require "nvchad.mappings"

-- add yours here

local map = vim.keymap.set

map("n", ";", ":", { desc = "CMD enter command mode" })
map("i", "jk", "<ESC>")
-- LSP
map("", "<leader>fr", "<cmd>Telescope lsp_references<CR>", { desc = "Find all references" })
map("n", "<leader>ww", vim.lsp.buf.code_action, { desc = "Code Actions" })

-- GitSigns
map("", "<leader>gy", "<cmd>Gitsigns blame_line<CR>", { desc = "Show blame information for current line in popup" })
map("", "<leader>gd", "<cmd>Gitsigns toggle_word_diff<CR>", { desc = "Show intra-line word-diff" })
map("", "<leader>gb", "<cmd>Gitsigns blame<CR>", { desc = "Show blame of current buffer" })
map("n", "<leader>gi", "<cmd>Gitsigns preview_hunk_inline<CR>", { desc = "Preview hunk inline" })
map("n", "<leader>gn", "<cmd>Gitsigns nav_hunk next<CR>", { desc = "Next git hunk" })
map("n", "<leader>gN", "<cmd>Gitsigns nav_hunk prev<CR>", { desc = "Previous git hunk" })
map("n", "<leader>gr", "<cmd>Gitsigns reset_hunk<CR>", { desc = "Revert hunk to old version" })

-- Auto-preview: while on, the hunk popup opens whenever the cursor rests on a
-- changed line (after 'updatetime'), and closes when the cursor moves away.
local hunk_autopreview = false
local hunk_autopreview_group = vim.api.nvim_create_augroup("GitsignsAutoPreview", { clear = true })

local function preview_hunk_unless_open()
  -- With the popup already open, preview_hunk would jump into it instead.
  if require("gitsigns.popup").is_open "hunk" then
    return
  end
  require("gitsigns").preview_hunk()
end

map("n", "<leader>gp", function()
  hunk_autopreview = not hunk_autopreview
  vim.api.nvim_clear_autocmds { group = hunk_autopreview_group }
  if hunk_autopreview then
    vim.api.nvim_create_autocmd("CursorHold", {
      group = hunk_autopreview_group,
      callback = preview_hunk_unless_open,
    })
    -- Show the hunk under the cursor straight away rather than after a pause.
    preview_hunk_unless_open()
  else
    local winid = require("gitsigns.popup").is_open "hunk"
    if winid then
      pcall(vim.api.nvim_win_close, winid, true)
    end
  end
  vim.notify("Hunk preview popup " .. (hunk_autopreview and "on" or "off"))
end, { desc = "Toggle hunk preview popup (old vs new)" })

-- Side-by-side diff (VSCode style): see utils/gitdiff.lua.
map("n", "<leader>gv", function()
  require("utils.gitdiff").toggle()
end, { desc = "Toggle side-by-side git diff of file" })

-- Folds
-- Enter toggles the fold under the cursor. Plain Enter is kept in special
-- buffers (quickfix/location list jump to the entry, q: runs the command) and
-- on lines outside any fold, where za would only raise E490.
map("n", "<CR>", function()
  if vim.bo.buftype ~= "" or vim.fn.getcmdwintype() ~= "" or vim.fn.foldlevel "." == 0 then
    return "<CR>"
  end
  return "za"
end, { expr = true, desc = "Toggle fold under cursor" })

-- map({ "n", "i", "v" }, "<C-s>", "<cmd> w <cr>")
