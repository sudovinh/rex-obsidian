-- Open Markdown tasks ("- [ ] ..."): spotting, labelling, and completing them. Pure.
local M = {}

local BULLET = "^(%s*[-*+]%s+)%[ %]"
local NUMBERED = "^(%s*%d+[.)]%s+)%[ %]"

-- The text before "[ ]", or nil when the line is not an open task.
local function marker(line)
  for _, pattern in ipairs({ BULLET, NUMBERED }) do
    local lead = line:match(pattern .. "%s") or line:match(pattern .. "$")
    if lead then
      return lead
    end
  end
end

-- The task's text without its marker, trimmed.
function M.label(line)
  local lead = marker(line)
  if not lead then
    return line
  end
  return (line:sub(#lead + 4):gsub("^%s+", ""):gsub("%s+$", ""))
end

-- content with line n's "[ ]" turned into "[x]", and the task's label. Line endings are
-- kept. Returns nil, err when line n is missing, not an open task, or (with want) not
-- the task labelled want.
function M.complete(content, n, want)
  local pos = 1
  for _ = 2, n do
    local nl = content:find("\n", pos, true)
    if not nl then
      return nil, "line " .. n .. " is past the end of the note"
    end
    pos = nl + 1
  end
  if pos > #content and n > 1 then
    return nil, "line " .. n .. " is past the end of the note"
  end
  local stop = content:find("\n", pos, true) or #content + 1
  local line = content:sub(pos, stop - 1):gsub("\r$", "")
  local lead = marker(line)
  if not lead then
    return nil, "line " .. n .. " is not an open task"
  end
  local label = M.label(line)
  if want and label ~= want then
    return nil, "line " .. n .. ' is now "' .. label .. '", not "' .. want .. '"'
  end
  local at = pos + #lead
  return content:sub(1, at - 1) .. "[x]" .. content:sub(at + 3), label
end

return M
