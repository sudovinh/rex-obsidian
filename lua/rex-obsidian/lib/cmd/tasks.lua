-- Open Tasks and Complete Task: unchecked "- [ ]" tasks across the vault.
local findlist = require("rex-obsidian.lib.findlist")
local fs = require("rex-obsidian.lib.fs")
local note = require("rex-obsidian.lib.cmd.note")
local paths = require("rex-obsidian.lib.paths")
local runtime = require("rex-obsidian.lib.runtime")
local search = require("rex-obsidian.lib.cmd.search")
local tasks = require("rex-obsidian.lib.tasks")
local ui = require("rex-obsidian.lib.ui")

local M = {}

-- shortcut: grep can't see fences, so "- [ ]" inside a code block lists too; parse in
-- Lua if that bothers people.
-- Open tasks as { rel, line, text, mtime }, newest note first; filter matches any case.
local function open_tasks(run, filter)
  local prune = findlist.prune_list(run.settings)
  local found = search.matches(run, findlist.tasks_argv(run.vault.path, prune))
  local want = filter and filter ~= "" and filter:lower()
  local out = {}
  for _, m in ipairs(found) do
    m.text = tasks.label(m.text)
    if not want or m.text:lower():find(want, 1, true) then
      out[#out + 1] = m
    end
  end
  return out
end

local function to_item(m, id)
  local title = m.text ~= "" and search.shorten(m.text) or "(empty task)"
  return { id = id, title = title, subtitle = paths.stem(m.rel) }
end

-- Asks for one of found; nil if cancelled. filter only words the error when found is empty.
local function pick(found, title, filter)
  if #found == 0 then
    error(filter and ('No open tasks match "' .. filter .. '"') or "No open tasks", 0)
  end
  local items = search.items(found, to_item)
  local placeholder = #found .. " open tasks"
  if #items < #found then
    placeholder = "Showing " .. #items .. " of " .. #found .. " open tasks"
  end
  local answer = ui.pick({ title = title, placeholder = placeholder, items = items })
  return found[tonumber(answer) or 0]
end

function M.open(opts, ctx, args)
  local run = runtime.ensure(opts, ctx, nil)
  if not run then
    return
  end
  local filter = args.text ~= nil and args.text ~= "" and tostring(args.text) or nil
  local found = open_tasks(run, filter)
  if ui.headless(ctx) then
    return { tasks = search.listing(found), total = #found }
  end
  local m = pick(found, "Obsidian: Open Tasks", filter)
  if m then
    ui.open(run, m.rel, ctx, m.line)
  end
end

-- Marks line n of the vault note rel done and returns its label. Raises when it is no
-- longer an open task, or not the one labelled want.
local function complete(run, rel, n, want)
  local abs = note.resolve(run, rel)
  if rel:lower():sub(-3) ~= ".md" then
    error(rel .. " is not a Markdown note.", 0)
  end
  local content = fs.read(abs)
  if not content then
    error(fs.icloud_placeholder(abs) and note.offloaded(rel) or ("No note at " .. rel), 0)
  end
  local done, label = tasks.complete(content, n, want)
  if not done then
    error(rel .. ": " .. label, 0)
  end
  local ok, werr = fs.replace(abs, done)
  if not ok then
    error("Could not write " .. rel .. ": " .. tostring(werr), 0)
  end
  return label
end

function M.done(opts, ctx, args)
  local run = runtime.ensure(opts, ctx, nil)
  if not run then
    return
  end
  if ui.headless(ctx) or args.path or args.line then
    local n = tonumber(args.line)
    if type(args.path) ~= "string" or args.path == "" or not n or n < 1 or n % 1 ~= 0 then
      error("Pass path=... and line=... to complete a task from the command line.", 0)
    end
    -- rex do may turn text like "1.10" into a number.
    local want = args.text ~= nil and tostring(args.text) or nil
    local label = complete(run, args.path, n, want)
    return { path = args.path, line = n, text = label }
  end
  local m = pick(open_tasks(run, nil), "Obsidian: Complete Task")
  if m then
    complete(run, m.rel, m.line, m.text)
  end
end

return M
