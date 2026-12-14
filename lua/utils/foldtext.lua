-- Fold text: first line with Treesitter highlighting + a gray " … ", then a
-- "+added ~changed -removed" summary when the fold hides git changes.

-- Unstaged gitsigns hunks for the buffer, or nil when it is not attached.
-- Reads gitsigns' internal cache rather than get_hunks(), which builds patch
-- text for every hunk; foldtext runs for every closed fold on every redraw.
local function git_hunks(bufnr)
  local ok, cache = pcall(function()
    return require("gitsigns.cache").cache
  end)
  if ok and cache then
    local bcache = cache[bufnr]
    return bcache and bcache.hunks
  end
  local has_gitsigns, gitsigns = pcall(require, "gitsigns")
  return has_gitsigns and gitsigns.get_hunks(bufnr) or nil
end

-- Same tally as gitsigns' own status (b:gitsigns_status_dict), over the hunks
-- that touch lines foldstart..foldend.
local function git_suffix(bufnr, foldstart, foldend)
  local added, changed, removed = 0, 0, 0
  for _, hunk in ipairs(git_hunks(bufnr) or {}) do
    -- A deletion has no lines of its own; it sits at the line before the gap.
    local first = math.max(hunk.added.start, 1)
    local last = hunk.added.start + math.max(hunk.added.count, 1) - 1
    if first <= foldend and last >= foldstart then
      if hunk.type == "add" then
        added = added + hunk.added.count
      elseif hunk.type == "delete" then
        removed = removed + hunk.removed.count
      else
        local delta = math.min(hunk.added.count, hunk.removed.count)
        changed = changed + delta
        added = added + hunk.added.count - delta
        removed = removed + hunk.removed.count - delta
      end
    end
  end

  local chunks = {}
  for _, part in ipairs {
    { added, "+", "GitSignsAdd" },
    { changed, "~", "GitSignsChange" },
    { removed, "-", "GitSignsDelete" },
  } do
    if part[1] > 0 then
      table.insert(chunks, { " " .. part[2] .. part[1], part[3] })
    end
  end
  return chunks
end

local function with_git_suffix(result)
  vim.list_extend(result, git_suffix(vim.api.nvim_get_current_buf(), vim.v.foldstart, vim.v.foldend))
  return result
end

function _G.FoldText()
  local lnum = vim.v.foldstart
  local line = vim.api.nvim_buf_get_lines(0, lnum - 1, lnum, false)[1]
  local suffix = { " … ", "Comment" }

  local ok, parser = pcall(vim.treesitter.get_parser, 0)
  if not ok or not parser then
    return with_git_suffix { { line, "Folded" }, suffix }
  end
  local query = vim.treesitter.query.get(parser:lang(), "highlights")
  if not query then
    return with_git_suffix { { line, "Folded" }, suffix }
  end

  local tree = parser:parse()[1]
  local result, pos, prev = {}, 0, nil

  for id, node in query:iter_captures(tree:root(), 0, lnum - 1, lnum) do
    local srow, scol, erow, ecol = node:range()
    if srow == lnum - 1 and erow == lnum - 1 then
      local hl = "@" .. query.captures[id]
      local text = line:sub(scol + 1, ecol)
      if prev and prev[1] == scol and prev[2] == ecol then
        result[#result][2] = hl -- same span captured again: later capture wins
      elseif scol >= pos then
        if scol > pos then
          table.insert(result, { line:sub(pos + 1, scol), "Folded" }) -- gap (spaces, punctuation)
        end
        table.insert(result, { text, hl })
        pos = ecol
        prev = { scol, ecol }
      end
    end
  end

  if pos < #line then
    table.insert(result, { line:sub(pos + 1), "Folded" })
  end
  table.insert(result, suffix)
  return with_git_suffix(result)
end
