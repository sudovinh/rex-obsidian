-- Pure text edits for notes. Existing bytes are never changed; entries are only inserted.
local M = {}

-- The document's line ending: CRLF if its first line break is one, else LF.
local function eol_of(text)
  local nl = text:find("\n", 1, true)
  if nl and nl > 1 and text:sub(nl - 1, nl - 1) == "\r" then
    return "\r\n"
  end
  return "\n"
end

local function with_eol(entry, eol)
  return (entry:gsub("\r?\n", eol))
end

local function ends_with_newline(text)
  return text:sub(-1) == "\n"
end

-- Bytes to append to a file whose content is `existing`.
function M.append_suffix(existing, entry)
  local eol = eol_of(existing)
  local body = with_eol(entry, eol) .. eol
  if existing == "" or ends_with_newline(existing) then
    return body
  end
  return eol .. body
end

-- Splits text into lines. Each keeps its terminator in `raw`; `text` has none.
local function split_lines(text)
  local lines, pos = {}, 1
  while pos <= #text do
    local nl = text:find("\n", pos, true)
    local last = nl or #text
    local raw = text:sub(pos, last)
    lines[#lines + 1] = { raw = raw, text = (raw:gsub("\r?\n$", "")) }
    pos = last + 1
  end
  return lines
end

local function is_rule(line)
  return line.text:match("^%-%-%-%s*$") ~= nil
end

-- Index of the closing "---" of a frontmatter block on line 1, or 0.
local function frontmatter_end(lines)
  if not (lines[1] and is_rule(lines[1])) then
    return 0
  end
  for i = 2, #lines do
    if is_rule(lines[i]) then
      return i
    end
  end
  return 0
end

-- Fence marker on a line: character and length, or nil.
local function fence_marker(text)
  local run = text:match("^ ? ? ?(```+)") or text:match("^ ? ? ?(~~~+)")
  if run then
    return run:sub(1, 1), #run
  end
end

local function closes_fence(text, char, len)
  local run = text:match("^ ? ? ?(" .. char .. "+)%s*$")
  return run ~= nil and #run >= len
end

-- Maps line index -> { level, title } for headings outside fenced code.
local function find_headings(lines, from)
  local headings, char, len = {}, nil, nil
  for i = from, #lines do
    local text = lines[i].text
    if char then
      if closes_fence(text, char, len) then
        char = nil
      end
    else
      local c, n = fence_marker(text)
      if c then
        char, len = c, n
      else
        local hashes, title = text:match("^%s*(#+)%s+(.-)%s*$")
        if hashes and #hashes <= 6 then
          headings[i] = { level = #hashes, title = title }
        end
      end
    end
  end
  return headings
end

local function trim(s)
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function is_heading(text)
  local hashes = trim(text):match("^(#+)%s+%S")
  return hashes ~= nil and #hashes <= 6
end

-- Finds the heading line and where its section ends (index of last section line).
local function find_section(lines, from, heading)
  local want = trim(heading)
  local level = #want:match("^#*")
  local headings = find_headings(lines, from)
  local start
  for i = from, #lines do
    local h = headings[i]
    if start and h and h.level <= level then
      return start, i - 1
    end
    if not start and h and trim(lines[i].text) == want then
      start = i
    end
  end
  if start then
    return start, #lines
  end
end

-- Builds text with `entry` inserted after line `idx` (0 = before the first line).
local function insert_after(lines, idx, entry, eol)
  local out = {}
  for i = 1, idx do
    out[#out + 1] = lines[i].raw
  end
  if idx > 0 and not ends_with_newline(lines[idx].raw) then
    out[#out + 1] = eol
  end
  out[#out + 1] = entry .. eol
  for i = idx + 1, #lines do
    out[#out + 1] = lines[i].raw
  end
  return table.concat(out)
end

local function last_content_line(lines, from, to)
  for i = to, from, -1 do
    if lines[i].text:match("%S") then
      return i
    end
  end
  return from
end

local function append_heading(existing, heading, entry, eol)
  local block = trim(heading) .. eol .. with_eol(entry, eol)
  if existing ~= "" and not existing:match("\n\r?\n$") then
    block = eol .. block
  end
  return existing .. M.append_suffix(existing, block)
end

function M.needs_rewrite(opts)
  if not opts then
    return false
  end
  return (opts.heading ~= nil and opts.heading ~= "") or opts.position == "start"
end

-- Full new content with `entry` inserted per opts { heading, position }.
-- Returns nil, err when opts.heading is not a Markdown heading.
function M.insert(existing, entry, opts)
  opts = opts or {}
  local eol = eol_of(existing)
  local heading = opts.heading ~= "" and opts.heading or nil
  local at_start = opts.position == "start"
  if heading and not is_heading(heading) then
    return nil, "heading must start with 1 to 6 '#' and a space, got '" .. trim(heading) .. "'"
  end
  if not heading and not at_start then
    return existing .. M.append_suffix(existing, entry)
  end
  local lines = split_lines(existing)
  local body = with_eol(entry, eol)
  local fm = frontmatter_end(lines)
  if not heading then
    return insert_after(lines, fm, body, eol)
  end
  local first, last = find_section(lines, fm + 1, heading)
  if not first then
    return append_heading(existing, heading, entry, eol)
  end
  if at_start then
    return insert_after(lines, first, body, eol)
  end
  return insert_after(lines, last_content_line(lines, first, last), body, eol)
end

-- First line plus the rest indented two spaces.
function M.entry_lines(first, rest)
  local out = { first }
  for _, line in ipairs(rest) do
    out[#out + 1] = "  " .. line
  end
  return table.concat(out, "\n")
end

-- Fenced block whose fence is longer than any backtick run inside.
function M.fence(text)
  local longest = 2
  for run in text:gmatch("`+") do
    if #run > longest then
      longest = #run
    end
  end
  local bar = string.rep("`", longest + 1)
  return bar .. "\n" .. text .. "\n" .. bar
end

return M
