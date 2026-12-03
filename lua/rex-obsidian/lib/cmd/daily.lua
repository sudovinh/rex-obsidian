-- Previous / Next Daily Note: step to the nearest existing daily note.
local dates = require("rex-obsidian.lib.dates")
local fs = require("rex-obsidian.lib.fs")
local note = require("rex-obsidian.lib.cmd.note")
local paths = require("rex-obsidian.lib.paths")
local runtime = require("rex-obsidian.lib.runtime")
local ui = require("rex-obsidian.lib.ui")

local M = {}

M.BACK = 3650
M.AHEAD = 366

local BAD_DATE = "Use date=YYYY-MM-DD"

local function parse_date(text)
  local y, m, d = text:match("^(%d%d%d%d)-(%d%d)-(%d%d)$")
  if not y then
    error(BAD_DATE, 0)
  end
  y, m, d = tonumber(y), tonumber(m), tonumber(d)
  local t = os.date("*t", os.time({ year = y, month = m, day = d, hour = 12 }))
  if t.year ~= y or t.month ~= m or t.day ~= d then
    error(BAD_DATE, 0)
  end
  return t
end

local function focused_label(ctx)
  if not ctx.block_id then
    return nil
  end
  local info = rex.session.describe_block({ block_id = ctx.block_id })
  local block = type(info) == "table" and info.block
  return type(block) == "table" and type(block.label) == "string" and block.label or nil
end

-- The day whose daily note path is the label, searched over the whole window.
local function day_of(run, label)
  for i = -M.BACK, M.AHEAD do
    local t = dates.add_days(run.now, i)
    if note.daily_path(run, t) == label then
      return t
    end
  end
end

local function start_day(run, ctx, args)
  if args.date then
    return parse_date(args.date)
  end
  local label = focused_label(ctx)
  return label and day_of(run, label) or run.now
end

-- Days from the start up to the window's edge, nearest first.
local function nearest(run, start, dir)
  local now = run.now
  local limit = dir < 0 and dates.add_days(now, -M.BACK) or dates.add_days(now, M.AHEAD)
  local stop = os.time({ year = limit.year, month = limit.month, day = limit.day, hour = 12 })
  local t = start
  while true do
    t = dates.add_days(t, dir)
    local at = os.time({ year = t.year, month = t.month, day = t.day, hour = 12 })
    if (dir < 0 and at < stop) or (dir > 0 and at > stop) then
      return nil
    end
    local rel = note.daily_path(run, t)
    if fs.exists(paths.join(run.vault.path, rel)) then
      return rel
    end
  end
end

-- dir is -1 (previous) or 1 (next).
function M.step(opts, ctx, args, dir)
  local run = runtime.ensure(opts, ctx, nil)
  if not run then
    return
  end
  local rel = nearest(run, start_day(run, ctx, args), dir)
  if not rel then
    error(dir < 0 and "No earlier daily note" or "No later daily note", 0)
  end
  ui.open(run, rel, ctx)
  return { path = rel }
end

return M
