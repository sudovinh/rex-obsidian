-- Find Note: pick a note to open; typed text with no match creates one.
local findlist = require("rex-obsidian.lib.findlist")
local fs = require("rex-obsidian.lib.fs")
local note = require("rex-obsidian.lib.cmd.note")
local runtime = require("rex-obsidian.lib.runtime")
local ui = require("rex-obsidian.lib.ui")

local M = {}

M.MAX_ITEMS = 2000

local MAX_BYTES = 60 * 1024
local TIMEOUT = 20

local function list_notes(run)
  local prune, skipped = findlist.prune_list(run.settings)
  for _, filter in ipairs(skipped) do
    rex.log("info", "rex-obsidian: skipping regex ignore filter " .. filter)
  end
  local argv, err = findlist.argv(run.vault.path, prune, run.os_name)
  if not argv then
    error(err, 0)
  end
  local res
  res, err = fs.exec(argv, TIMEOUT)
  if not res then
    error(err, 0)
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
  local items, shown, total =
    findlist.items(list_notes(run), M.MAX_ITEMS, MAX_BYTES, rex.json.encode)
  local placeholder = "Filter notes"
  if shown < total then
    placeholder = "Showing " .. shown .. " most recent of " .. total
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
  local rel = answer
  if type(answer) == "table" then
    local title = trim(answer.text or "")
    if title == "" then
      return
    end
    rel = note.create_titled(run, title)
  end
  ui.open(run, rel, ctx)
end

return M
