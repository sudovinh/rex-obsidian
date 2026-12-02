-- Find Note: pick a note to open; typed text with no match creates one.
local findlist = require("rex-obsidian.lib.findlist")
local fs = require("rex-obsidian.lib.fs")
local note = require("rex-obsidian.lib.cmd.note")
local runtime = require("rex-obsidian.lib.runtime")
local ui = require("rex-obsidian.lib.ui")

local M = {}

M.MAX_ITEMS = 2000

local MAX_BYTES = 60 * 1024
M.TIMEOUT = 20

-- The vault's notes, or nil and an error when find can't run.
function M.list_notes(run)
  local prune, skipped = findlist.prune_list(run.settings)
  for _, filter in ipairs(skipped) do
    rex.log("info", "rex-obsidian: skipping regex ignore filter " .. filter)
  end
  local argv, err = findlist.argv(run.vault.path, prune, run.os_name)
  if not argv then
    return nil, err
  end
  local res
  res, err = fs.exec(argv, M.TIMEOUT)
  if not res then
    return nil, err
  end
  -- find exits non-zero on unreadable folders but still lists the rest.
  if res.code ~= 0 then
    rex.log(
      "warn",
      "rex-obsidian: find exited " .. tostring(res.code) .. ": " .. tostring(res.stderr)
    )
  end
  return findlist.parse(res.stdout, run.vault.path)
end

local function trim(s)
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

function M.run(opts, ctx)
  if ui.headless(ctx) then
    error("Find Note needs a Rex app to pick from; run it from the palette.", 0)
  end
  local run = runtime.ensure(opts, ctx, nil)
  if not run then
    return
  end
  local entries, err = M.list_notes(run)
  if not entries then
    error(err, 0)
  end
  local items, shown, total, rels = findlist.items(entries, M.MAX_ITEMS, MAX_BYTES, rex.json.encode)
  local placeholder = "Filter notes"
  if shown < total then
    placeholder = "Showing " .. shown .. " most recent of " .. total .. "; type a name to open any"
  end
  local answer = ui.pick({
    title = "Obsidian: Find Note",
    placeholder = placeholder,
    items = items,
    allow_other = true,
  })
  if answer == nil then
    return
  end
  local rel = rels[tonumber(answer) or 0]
  if type(answer) == "table" then
    local title = trim(answer.text or "")
    if title == "" then
      return
    end
    -- The list may be trimmed, so look through every note before creating one.
    rel = findlist.match(entries, title) or note.create_titled(run, title)
  elseif not rel then
    error("Note not found: " .. tostring(answer), 0)
  end
  ui.open(run, rel, ctx)
end

return M
