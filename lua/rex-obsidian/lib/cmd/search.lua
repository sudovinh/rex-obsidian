-- Search Notes: notes containing some text (literal, any case), newest first.
local find = require("rex-obsidian.lib.cmd.find")
local findlist = require("rex-obsidian.lib.findlist")
local fs = require("rex-obsidian.lib.fs")
local paths = require("rex-obsidian.lib.paths")
local runtime = require("rex-obsidian.lib.runtime")
local ui = require("rex-obsidian.lib.ui")

local M = {}

local TITLE = "Obsidian: Search Notes"
local MAX_BYTES = 60 * 1024
local MAX_LINE = 200
local MAX_OUTPUT = 1024 * 1024

-- Runs a grep argv from findlist; matches as { rel, line, text, mtime }, newest first.
function M.matches(run, argv)
  local res, err = fs.exec(argv, find.TIMEOUT)
  if not res then
    error(err, 0)
  end
  -- find passes on grep's exit 1 (no match in a batch); anything else is worth a note.
  if res.code ~= 0 and res.code ~= 1 then
    rex.log(
      "warn",
      "rex-obsidian: search exited " .. tostring(res.code) .. ": " .. tostring(res.stderr)
    )
  end
  local found = findlist.parse_grep(res.stdout, run.vault.path)
  local mtimes = {}
  for _, e in ipairs(find.list_notes(run) or {}) do
    mtimes[e.rel] = e.mtime
  end
  for _, m in ipairs(found) do
    m.mtime = mtimes[m.rel] or 0
  end
  table.sort(found, function(a, b)
    if a.mtime ~= b.mtime then
      return a.mtime > b.mtime
    end
    if a.rel ~= b.rel then
      return a.rel < b.rel
    end
    return a.line < b.line
  end)
  return found
end

local function trim(s)
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- s trimmed and cut to MAX_LINE bytes on a character boundary.
function M.shorten(s)
  s = trim(s)
  if #s > MAX_LINE then
    s = s:sub(1, MAX_LINE):gsub("[\192-\255][\128-\191]*$", "") .. "…"
  end
  return s
end

local function to_item(m, id)
  return { id = id, title = paths.stem(m.rel), subtitle = M.shorten(m.text), icon = "document" }
end

-- Picker items for found, made by to_item(m, id), within the item and size caps.
function M.items(found, make)
  local items, bytes = {}, 0
  for _, m in ipairs(found) do
    local item = make(m, tostring(#items + 1))
    bytes = bytes + #rex.json.encode(item) + 1
    if #items >= find.MAX_ITEMS or bytes > MAX_BYTES then
      break
    end
    items[#items + 1] = item
  end
  return items
end

-- found as { path, line, text } for rex do, within the item cap and MAX_OUTPUT bytes.
function M.listing(found)
  local out, bytes = {}, 0
  for i = 1, math.min(#found, find.MAX_ITEMS) do
    bytes = bytes + #found[i].rel + #found[i].text
    if bytes > MAX_OUTPUT then
      break
    end
    out[i] = { path = found[i].rel, line = found[i].line, text = found[i].text }
  end
  return out
end

local function ask_text(ctx, args)
  if args.text ~= nil then
    return tostring(args.text)
  end
  if ui.headless(ctx) then
    error("Pass text=... to search from the command line.", 0)
  end
  return ui.input({ title = TITLE, placeholder = "Text to find" })
end

function M.run(opts, ctx, args)
  local run = runtime.ensure(opts, ctx, nil)
  if not run then
    return
  end
  local text = ask_text(ctx, args)
  if text == nil or text == "" then
    return
  end
  local prune = findlist.prune_list(run.settings)
  local found = M.matches(run, findlist.grep_argv(run.vault.path, prune, text))
  if #found == 0 then
    error('No notes contain "' .. text .. '"', 0)
  end
  if ui.headless(ctx) then
    return { matches = M.listing(found), total = #found }
  end
  local items = M.items(found, to_item)
  local placeholder = #found .. ' notes contain "' .. text .. '"'
  if #items < #found then
    placeholder = "Showing " .. #items .. " of " .. #found .. ' notes containing "' .. text .. '"'
  end
  local answer = ui.pick({ title = TITLE, placeholder = placeholder, items = items })
  local m = found[tonumber(answer) or 0]
  if m then
    ui.open(run, m.rel, ctx)
  end
end

return M
