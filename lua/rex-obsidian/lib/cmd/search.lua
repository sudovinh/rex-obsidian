-- Search Notes: notes containing some text (literal, any case), newest first.
local find = require("rex-obsidian.lib.cmd.find")
local findlist = require("rex-obsidian.lib.findlist")
local fs = require("rex-obsidian.lib.fs")
local runtime = require("rex-obsidian.lib.runtime")
local ui = require("rex-obsidian.lib.ui")

local M = {}

local TITLE = "Obsidian: Search Notes"
local MAX_BYTES = 60 * 1024
local MAX_LINE = 200

-- Matches as { rel, line, text, mtime }, newest first.
local function matches(run, text)
  local prune = findlist.prune_list(run.settings)
  local res, err = fs.exec(findlist.grep_argv(run.vault.path, prune, text), find.TIMEOUT)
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
    return a.rel < b.rel
  end)
  return found
end

local function trim(s)
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function to_item(m, id)
  local line = trim(m.text)
  if #line > MAX_LINE then
    line = line:sub(1, MAX_LINE):gsub("[\192-\255][\128-\191]*$", "") .. "…"
  end
  return {
    id = id,
    title = (m.rel:match("[^/]*$"):gsub("%.md$", "")),
    subtitle = line,
    icon = "document",
  }
end

local function ask_text(ctx, args)
  if args.text then
    return args.text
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
  local found = matches(run, text)
  if #found == 0 then
    error('No notes contain "' .. text .. '"', 0)
  end
  if ui.headless(ctx) then
    local out = {}
    for i = 1, math.min(#found, find.MAX_ITEMS) do
      out[i] = { path = found[i].rel, line = found[i].line, text = found[i].text }
    end
    return { matches = out }
  end
  local items, bytes = {}, 0
  for _, m in ipairs(found) do
    local item = to_item(m, tostring(#items + 1))
    bytes = bytes + #rex.json.encode(item) + 1
    if #items >= find.MAX_ITEMS or bytes > MAX_BYTES then
      break
    end
    items[#items + 1] = item
  end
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
