-- Side-by-side git diff (VSCode style): the index version on the left, the
-- working file on the right. Used by <leader>gv and Telescope's git_status.
local M = {}

local function base_windows()
  local wins = {}
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(win)):match "^gitsigns://" then
      table.insert(wins, win)
    end
  end
  return wins
end

function M.is_open()
  return #base_windows() > 0
end

-- Whether the old-version window in this tab belongs to this buffer.
local function paired_with(buf)
  for _, win in ipairs(base_windows()) do
    if vim.w[win].gitdiff_for == buf then
      return true
    end
  end
  return false
end

-- Diff windows in this tab other than the given one.
local function other_diff_windows(win)
  for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if w ~= win and vim.wo[w].diff then
      return true
    end
  end
  return false
end

-- <Tab>/<S-Tab> in the old-version window cycle the file next to it instead,
-- since that window is locked to its buffer.
local function cycle_from_base(direction)
  return function()
    for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
      if win ~= vim.api.nvim_get_current_win() and vim.wo[win].diff then
        vim.api.nvim_set_current_win(win)
        require("nvchad.tabufline")[direction]()
        return
      end
    end
  end
end

function M.close()
  for _, win in ipairs(base_windows()) do
    pcall(vim.api.nvim_win_close, win, true)
  end
  vim.cmd "diffoff!"
end

-- Keep the old-version buffer out of NvChad's buffer list, so <Tab> never
-- cycles into it.
local function unlist(buf)
  vim.bo[buf].buflisted = false
  if vim.t.bufs then
    vim.t.bufs = vim.tbl_filter(function(b)
      return b ~= buf
    end, vim.t.bufs)
  end
end

-- Diff the current buffer. Any diff already open in this tab is closed first,
-- so opening another file replaces it instead of stacking splits. The tab is
-- then in diff mode: files switched to in it are diffed too (see below).
function M.open()
  vim.t.gitdiff = true
  M.close()
  local file_buf = vim.api.nvim_get_current_buf()
  require("gitsigns").diffthis(nil, { vertical = true, split = "aboveleft", unified = false }, function()
    vim.schedule(function()
      for _, win in ipairs(base_windows()) do
        -- Lines only in the old version count as "added" in diff mode; show
        -- them red here so the left side reads as what was removed.
        vim.wo[win].winhighlight = "DiffAdd:DiffDelete"
        vim.w[win].gitdiff_for = file_buf
        -- Nothing else may replace the old version in this window.
        vim.wo[win].winfixbuf = true
        local base_buf = vim.api.nvim_win_get_buf(win)
        unlist(base_buf)
        vim.keymap.set("n", "<Tab>", cycle_from_base "next", { buffer = base_buf, desc = "buffer goto next" })
        vim.keymap.set("n", "<S-Tab>", cycle_from_base "prev", { buffer = base_buf, desc = "buffer goto prev" })
      end
    end)
  end)
end

function M.toggle()
  if M.is_open() then
    vim.t.gitdiff = false
    M.close()
  else
    M.open()
  end
end

local pending = vim.api.nvim_create_augroup("GitDiffPending", { clear = true })

-- Open the diff for a buffer that was just opened. gitsigns attaches a moment
-- after the buffer loads, and diffthis does nothing until it has, so wait for
-- its first update. Files gitsigns never attaches to (untracked, deleted) stop
-- waiting after a few seconds and just stay open as normal buffers.
function M.open_when_attached(bufnr)
  local function open_if_current()
    if vim.api.nvim_get_current_buf() == bufnr then
      M.open()
    end
  end

  local function attached()
    local bcache = require("gitsigns.cache").cache[bufnr]
    return bcache ~= nil and bcache.hunks ~= nil
  end

  if attached() then
    open_if_current()
    return
  end

  vim.api.nvim_clear_autocmds { group = pending }
  vim.api.nvim_create_autocmd("User", {
    group = pending,
    pattern = "GitSignsUpdate",
    callback = function(args)
      -- The first update fires during attach, before the buffer's state
      -- exists; keep waiting until the hunks have been computed.
      if args.data and args.data.buffer == bufnr and attached() then
        vim.schedule(open_if_current)
        return true -- delete this autocmd
      end
    end,
  })
  vim.defer_fn(function()
    vim.api.nvim_clear_autocmds { group = pending }
  end, 5000)
end

-- In a tab in diff mode, the diff follows the file: diff mode is tied to the
-- buffer shown in a window, so switching buffers (<Tab>, :e, Telescope) would
-- otherwise leave the new file undiffed next to the previous file's old version.
vim.api.nvim_create_autocmd("BufWinEnter", {
  group = vim.api.nvim_create_augroup("GitDiffFollow", { clear = true }),
  callback = function(args)
    if vim.bo[args.buf].buftype ~= "" or args.file:match "^gitsigns://" then
      return
    end
    vim.schedule(function()
      if vim.api.nvim_get_current_buf() ~= args.buf then
        return
      end
      if not vim.t.gitdiff then
        -- Neovim restores 'diff' for a buffer shown in a window where it was
        -- diffed before; with nothing left to diff against, turn it off.
        if vim.wo.diff and not other_diff_windows(vim.api.nvim_get_current_win()) then
          vim.cmd "diffoff"
        end
        return
      end
      if paired_with(args.buf) then
        return
      end
      -- Drop the previous file's old version now; a file gitsigns cannot diff
      -- (untracked, outside git) is then just shown on its own.
      M.close()
      M.open_when_attached(args.buf)
    end)
  end,
})

return M
