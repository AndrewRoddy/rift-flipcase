-- rift-flipcase: Neovim's `~` for rift.
--
-- Normal mode: flips the case of the character under the cursor and moves
-- one character right (staying put on the last character of the line).
-- Visual mode (v, V and <C-v>): flips the case of everything selected,
-- leaves Visual and puts the cursor at the start of the selection.
--
-- rift doesn't pass counts to plugins, so `5~` only flips one character.
-- Use `:FlipCase 5` instead.
--
-- Besides ASCII, letters in Latin-1, Latin Extended-A, Greek and Cyrillic
-- are flipped. Anything else (digits, symbols, ß, CJK...) is left alone.
local M = {
  name = "rift-flipcase",
  version = "0.1.0",
  api_level = 1,
  options = {
    key = { type = "string", default = "~", desc = "Key that flips case in Normal and Visual mode (\"\" for none)" },
  },
}

-- The other-case version of code point `cp`, or `cp` itself.
local function flip_cp(cp)
  -- ASCII
  if cp >= 0x41 and cp <= 0x5A then return cp + 32 end
  if cp >= 0x61 and cp <= 0x7A then return cp - 32 end
  if cp < 0xC0 then return cp end
  -- Latin-1 (× and ÷ sit among the letters, and ß has no single capital)
  if cp <= 0xDE then return (cp == 0xD7) and cp or cp + 32 end
  if cp <= 0xFE then return (cp == 0xF7 or cp == 0xDF) and cp or cp - 32 end
  if cp == 0xFF then return 0x178 end
  if cp == 0x178 then return 0xFF end
  -- Latin Extended-A. Turkish dotted/dotless i pair with plain ASCII i/I.
  if cp == 0x130 then return 0x69 end
  if cp == 0x131 then return 0x49 end
  if cp == 0x17F then return 0x53 end -- long s
  -- Most of the block is capital-then-small pairs starting on an even code
  -- point; two stretches start on an odd one.
  if (cp >= 0x100 and cp <= 0x137) or (cp >= 0x14A and cp <= 0x177) then return cp ~ 1 end
  if (cp >= 0x139 and cp <= 0x148) or (cp >= 0x179 and cp <= 0x17E) then
    return (cp % 2 == 1) and cp + 1 or cp - 1
  end
  -- Greek
  if cp >= 0x391 and cp <= 0x3A9 then return (cp == 0x3A2) and cp or cp + 32 end
  if cp >= 0x3B1 and cp <= 0x3C9 then return (cp == 0x3C2) and 0x3A3 or cp - 32 end
  if cp == 0x386 then return 0x3AC end
  if cp == 0x3AC then return 0x386 end
  if cp >= 0x388 and cp <= 0x38A then return cp + 37 end
  if cp >= 0x3AD and cp <= 0x3AF then return cp - 37 end
  if cp == 0x38C then return 0x3CC end
  if cp == 0x3CC then return 0x38C end
  if cp == 0x38E or cp == 0x38F then return cp + 63 end
  if cp == 0x3CD or cp == 0x3CE then return cp - 63 end
  -- Cyrillic
  if cp >= 0x400 and cp <= 0x40F then return cp + 80 end
  if cp >= 0x410 and cp <= 0x42F then return cp + 32 end
  if cp >= 0x430 and cp <= 0x44F then return cp - 32 end
  if cp >= 0x450 and cp <= 0x45F then return cp - 80 end
  return cp
end

-- One character: an ASCII byte or a UTF-8 lead byte and its continuation
-- bytes. A stray continuation byte doesn't match and is left as it is.
local CHAR = "[%z\1-\127\192-\255][\128-\191]*"

local function flip_text(s)
  return (s:gsub(CHAR, function(c)
    if #c == 1 then
      local b = c:byte()
      if (b >= 0x41 and b <= 0x5A) or (b >= 0x61 and b <= 0x7A) then
        return string.char(b ~ 0x20)
      end
      return c
    end
    local ok, cp = pcall(utf8.codepoint, c)
    if not ok then return c end
    local f = flip_cp(cp)
    return f == cp and c or utf8.char(f)
  end))
end

-- The byte index (1-based) just past the character starting at `i`.
local function next_char(line, i)
  i = i + 1
  while i <= #line do
    local b = line:byte(i)
    if b < 0x80 or b >= 0xC0 then break end
    i = i + 1
  end
  return i
end

-- The byte index (1-based) of the last character in `line`.
local function last_char(line)
  local i = #line
  while i > 1 do
    local b = line:byte(i)
    if b < 0x80 or b >= 0xC0 then break end
    i = i - 1
  end
  return i
end

local function editable(buf)
  local info = buf:info()
  return info.kind == "file" and not info.read_only
end

-- Flip `count` characters starting at the cursor, like `~` (`count~`).
function M.flip(count)
  count = math.max(1, count or 1)
  local buf, win = rift.buf(), rift.win()
  if not editable(buf) then return end
  local cur = win:cursor()
  local line = buf:line(cur.row)
  if line == "" then return end
  local s = math.min(cur.col + 1, last_char(line))
  local e = s
  for _ = 1, count do
    if e > #line then break end
    e = next_char(line, e)
  end
  local flipped = flip_text(line:sub(s, e - 1))
  local new = line:sub(1, s - 1) .. flipped .. line:sub(e)
  if new ~= line then buf:set_lines(cur.row, cur.row, { new }) end
  -- The cursor goes to the character after the flipped ones, or stays on
  -- the last one when the flip reached the end of the line.
  local after = s + #flipped
  local col = (after <= #new) and after - 1 or last_char(new) - 1
  win:set_cursor({ row = cur.row, col = col })
end

-- Screen width of character `c` starting at screen column `v`.
local function width(c, v, ts)
  if c == "\t" then return ts - v % ts end
  return 1
end

-- The screen column the character at byte `col` (0-based) starts at.
local function vcol(line, col, ts)
  local v, i = 0, 1
  while i <= col and i <= #line do
    local j = next_char(line, i)
    v = v + width(line:sub(i, j - 1), v, ts)
    i = j
  end
  return v
end

-- Flip the characters of `line` that sit within screen columns
-- left..right (inclusive). A character that is partly inside counts.
local function flip_columns(line, left, right, ts)
  local out, v, i = {}, 0, 1
  while i <= #line do
    local j = next_char(line, i)
    local c = line:sub(i, j - 1)
    local w = width(c, v, ts)
    out[#out + 1] = (v <= right and v + w - 1 >= left) and flip_text(c) or c
    v, i = v + w, j
  end
  return table.concat(out)
end

local function ordered(r)
  local a, b = r.anchor, r.head
  if b.row < a.row or (b.row == a.row and b.col < a.col) then a, b = b, a end
  return a, b
end

-- Flip everything selected: the live Visual selection plus any banked
-- regions.
function M.flip_selection()
  local buf, win = rift.buf(), rift.win()
  if not editable(buf) then return end
  local regions = buf:selection()
  if #regions == 0 then return end
  local ts = buf:opt("tabwidth") or 4

  local new, target = {}, nil
  local function get(row) return new[row] or buf:line(row) end
  for _, r in ipairs(regions) do
    local first, last = ordered(r)
    local cursor
    if r.kind == "line" then
      for row = first.row, last.row do new[row] = flip_text(get(row)) end
      cursor = { row = first.row, col = 0 }
    elseif r.kind == "block" then
      local la, lh = buf:line(r.anchor.row), buf:line(r.head.row)
      local va, vh = vcol(la, r.anchor.col, ts), vcol(lh, r.head.col, ts)
      local left, right = math.min(va, vh), math.max(va, vh)
      local top = math.min(r.anchor.row, r.head.row)
      local bottom = math.max(r.anchor.row, r.head.row)
      for row = top, bottom do new[row] = flip_columns(get(row), left, right, ts) end
      -- Top-left corner of the block.
      local tl = get(top)
      local col, i, v = 0, 1, 0
      while i <= #tl do
        local j = next_char(tl, i)
        local w = width(tl:sub(i, j - 1), v, ts)
        if v + w > left then break end
        v, i = v + w, j
        col = i - 1
      end
      cursor = { row = top, col = math.min(col, math.max(0, last_char(tl) - 1)) }
    else
      -- Charwise: from the first position through the whole last character.
      for row = first.row, last.row do
        local line = get(row)
        local s = (row == first.row) and first.col + 1 or 1
        local e
        if row == last.row then
          e = (last.col + 1 <= #line) and next_char(line, last.col + 1) - 1 or #line
        else
          e = #line
        end
        new[row] = line:sub(1, s - 1) .. flip_text(line:sub(s, e)) .. line:sub(e + 1)
      end
      cursor = { row = first.row, col = first.col }
    end
    if not target or cursor.row < target.row
      or (cursor.row == target.row and cursor.col < target.col) then
      target = cursor
    end
  end

  -- Leave Visual and drop the banked regions: the first mode:normal banks
  -- the live selection, the second clears the bank.
  rift.action.run("mode:normal")
  rift.action.run("mode:normal")
  -- Undo puts the cursor back where it was before the edit, so move it
  -- first. Then `u` lands at the start of the selection, like in Neovim.
  if target then win:set_cursor(target) end

  -- One edit per run of changed rows. Line counts don't change, so order
  -- doesn't matter.
  local rows = {}
  for row in pairs(new) do rows[#rows + 1] = row end
  table.sort(rows)
  local i = 1
  while i <= #rows do
    local s, e = rows[i], rows[i]
    while rows[i + 1] == e + 1 do
      i = i + 1
      e = rows[i]
    end
    local run = {}
    for row = s, e do run[#run + 1] = new[row] end
    buf:set_lines(s, e, run)
    i = i + 1
  end
  if target then win:set_cursor(target) end
end

function M.setup(opts)
  opts = opts or {}
  rift.cmd.register("FlipCase", function(ctx)
    M.flip(tonumber(ctx.args[1] or "") or 1)
  end, { desc = "Flip the case of N characters (default 1) from the cursor" })
  rift.cmd.register("FlipCaseSelection", function() M.flip_selection() end,
    { desc = "Flip the case of the selection" })

  local key = opts.key
  if key == nil then key = "~" end
  if key == "" or key == false then return end
  rift.map.set("n", key, function() M.flip(1) end, { desc = "Flip the case of the character" })
  rift.map.set("v", key, function() M.flip_selection() end, { desc = "Flip the case of the selection" })
end

M._flip_text = flip_text

return M
