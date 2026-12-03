-- Today's daily note and new titled notes.
local dates = require("rex-obsidian.lib.dates")
local fs = require("rex-obsidian.lib.fs")
local location = require("rex-obsidian.lib.location")
local paths = require("rex-obsidian.lib.paths")
local runtime = require("rex-obsidian.lib.runtime")
local setup = require("rex-obsidian.lib.cmd.setup")
local templates = require("rex-obsidian.lib.templates")
local ui = require("rex-obsidian.lib.ui")

local M = {}

local TITLE = "Obsidian: New Note"
local FROM_QUICKADD = "Today's note comes from QuickAdd. Run Obsidian: Today first, "
  .. "or set daily.folder and daily.format to where QuickAdd puts it."

local function daily_templater(rel)
  return "Created "
    .. rel
    .. " without its template: the daily template uses Templater, which needs Obsidian. "
    .. "Set daily.quickadd to run a QuickAdd choice instead."
end

local function templater_notice(rel, name)
  return "Created "
    .. rel
    .. " without template "
    .. name
    .. ": it uses Templater, which needs Obsidian. Use a QuickAdd action for it instead."
end

-- Absolute path of a vault-relative path; raises if it leaves the vault.
local function resolve(run, rel)
  local abs, err = paths.resolve(run.vault.path, rel)
  if not abs then
    error(rel .. ": " .. err, 0)
  end
  return abs
end

function M.offloaded(rel)
  return rel .. " is offloaded to iCloud. Download it in Finder first."
end

-- Folder plus the date t (default today) formatted; formats with "/" make subfolders.
function M.daily_path(run, t)
  local daily = run.settings.daily
  return paths.join(daily.folder, dates.format(daily.format, t or run.now) .. ".md")
end

-- Creates abs with content unless it appeared meanwhile.
local function create(abs, rel, content)
  local ok, err = fs.create(abs, content)
  if not ok and not fs.exists(abs) then
    return nil, "Could not create " .. rel .. ": " .. tostring(err)
  end
  return true
end

-- Template text, or nil plus a Templater notice when the body needs Obsidian.
local function template_body(abs, vars, notice)
  local text = fs.read(abs)
  if not text then
    return nil
  end
  if templates.has_templater(text) then
    return "", notice
  end
  return templates.render(text, vars)
end

-- Checks today's note can be used without creating it. Returns rel, abs, and whether
-- it exists, or nil and why. When QuickAdd makes the note, it is only used once it exists.
function M.check_daily(run)
  local rel = M.daily_path(run)
  local abs, err = paths.resolve(run.vault.path, rel)
  if not abs then
    return nil, rel .. ": " .. err
  end
  if fs.exists(abs) then
    return rel, abs, true
  end
  if run.settings.daily.quickadd then
    return nil, FROM_QUICKADD
  end
  if fs.icloud_placeholder(abs) then
    return nil, M.offloaded(rel)
  end
  return rel, abs, false
end

-- Returns today's note, creating it from the daily template if missing. A third
-- value is a notice to show after opening when the template needs Templater.
function M.ensure_daily(run)
  local daily = run.settings.daily
  local rel, abs, found = M.check_daily(run)
  if not rel then
    return nil, abs
  end
  if found then
    return rel
  end
  local err
  local content, notice = "", nil
  if daily.template then
    local tpl, tpl_err = paths.resolve(run.vault.path, daily.template)
    if not tpl then
      return nil, "Daily template " .. daily.template .. ": " .. tpl_err
    end
    content, notice = template_body(
      tpl,
      { title = paths.stem(rel), now = run.now, daily_format = daily.format },
      daily_templater(rel)
    )
    if not content then
      return nil, "Daily template " .. daily.template .. " not found."
    end
  end
  local ok
  ok, err = create(abs, rel, content)
  if not ok then
    return nil, err
  end
  return rel, nil, notice
end

function M.today(opts, ctx)
  local run = runtime.ensure(opts, ctx, nil)
  if not run then
    return
  end
  local qa = run.settings.daily.quickadd
  if qa then
    -- Required here: the QuickAdd command is only needed for this hand-off.
    local quickadd = require("rex-obsidian.lib.cmd.quickadd")
    if opts.quickadd == false then
      error(quickadd.DISABLED, 0)
    end
    quickadd.open(run, qa, {})
    return
  end
  local rel, err, notice = M.ensure_daily(run)
  if not rel then
    error(err, 0)
  end
  ui.open(run, rel, ctx)
  if notice then
    error(notice, 0)
  end
end

-- Vault-relative path of a template, looked up in the templates folder, then the vault.
local function find_template(run, name)
  name = paths.with_md(name)
  local folder = run.settings.templates_folder
  local candidates = folder and { paths.join(folder, name), name } or { name }
  for _, rel in ipairs(candidates) do
    local abs = paths.resolve(run.vault.path, rel)
    if abs and fs.exists(abs) then
      return rel
    end
  end
  error("Template " .. name .. " not found.", 0)
end

local function taken(abs)
  return fs.exists(abs) or fs.icloud_placeholder(abs)
end

-- Creates a note for a typed title in folder (default: the new-file location) and
-- returns its path. Content comes from the template, else `body`, else is empty.
-- A second value is a notice when the template needs Templater.
function M.create_titled(run, title, template_rel, folder, body)
  folder = folder or run.settings.new_file.folder
  local base = resolve(run, paths.join(folder, paths.clean_title(title) .. ".md"))
  local abs = paths.available(base, taken)
  local rel = abs:sub(#run.vault.path + 2)
  local content, notice = body or "", nil
  if template_rel then
    local vars = {
      title = paths.stem(rel),
      now = run.now,
      date_format = run.settings.date_format,
      time_format = run.settings.time_format,
    }
    content, notice = template_body(
      resolve(run, template_rel),
      vars,
      templater_notice(rel, paths.stem(template_rel))
    )
    if not content then
      error("Template " .. template_rel .. " not found.", 0)
    end
  end
  local ok, err = create(abs, rel, content)
  if not ok then
    error(err, 0)
  end
  return rel, notice
end

-- Pick id for "No template"; Rex rejects empty ids. Real ids end in ".md".
local NO_TEMPLATE = "none"

-- Pick items for the .md files in the templates folder, or nil if there are none.
local function template_items(run)
  local folder = run.settings.templates_folder
  local dir = folder and paths.resolve(run.vault.path, folder)
  if not dir or not fs.is_dir(dir) then
    return nil
  end
  -- -H follows a symlinked templates folder.
  local res, err = fs.exec({ "find", "-H", dir, "-name", "*.md" }, 20)
  if not res then
    rex.log("warn", "rex-obsidian: could not list templates: " .. tostring(err))
    return nil
  end
  -- find exits non-zero on unreadable folders but still lists the rest.
  if res.code ~= 0 then
    rex.log(
      "warn",
      "rex-obsidian: find exited " .. tostring(res.code) .. ": " .. tostring(res.stderr)
    )
  end
  local found = {}
  for line in res.stdout:gmatch("[^\n]+") do
    if line:sub(1, #dir + 1) == dir .. "/" then
      found[#found + 1] = line:sub(#dir + 2)
    end
  end
  if #found == 0 then
    return nil
  end
  table.sort(found)
  local items = { { id = NO_TEMPLATE, title = "No template" } }
  for _, rel in ipairs(found) do
    local text = fs.read(dir .. "/" .. rel) or ""
    items[#items + 1] = {
      id = rel,
      title = paths.stem(rel),
      detail = templates.has_templater(text) and "Templater" or nil,
    }
  end
  return items
end

local function ask_title(ctx, args)
  if args.title then
    return args.title
  end
  if ui.headless(ctx) then
    error("Pass title=... to create a note from the command line.", 0)
  end
  return ui.input({ title = TITLE, placeholder = "Note title" })
end

-- Template path relative to the vault, "" for none, or nil if cancelled.
local function ask_template(run, ctx, args, spec)
  if spec.template then
    return find_template(run, spec.template)
  end
  if args.template then
    return args.template ~= "" and find_template(run, args.template) or ""
  end
  if ui.headless(ctx) then
    return ""
  end
  local items = template_items(run)
  if not items then
    return ""
  end
  local id = ui.pick({ title = TITLE .. ": Template", items = items })
  if id == nil then
    return nil
  elseif id == NO_TEMPLATE or id == "" then
    return ""
  end
  return paths.join(run.settings.templates_folder, id)
end

-- Saves the folder picked in New Note's list as this vault's last one. Reads the state
-- again so changes made since this run started aren't lost. A failure is only logged:
-- the note exists and still opens.
local function remember(run, folder)
  local state, err = runtime.read_state(run.env)
  if not err then
    state.last_folders = state.last_folders or {}
    state.last_folders[run.vault.path] = folder
    local _
    _, err = setup.write(run.env, state)
  end
  if err then
    rex.log("warn", "rex-obsidian: could not remember the folder: " .. err)
  end
end

-- spec = { folder, template } for custom actions; vault_name picks their vault.
function M.new(opts, ctx, args, spec, vault_name)
  spec = spec or {}
  local run = runtime.ensure(opts, ctx, vault_name)
  if not run then
    return
  end
  local folder, asked = spec.folder, false
  if folder == nil then
    local last = (run.state.last_folders or {})[run.vault.path]
    folder, asked =
      location.folder(run, ctx, args, run.settings.new_file.folder, TITLE .. ": Folder", last)
    if folder == nil then
      return
    end
  end
  local title = ask_title(ctx, args)
  if title == nil then
    return
  end
  local template = ask_template(run, ctx, args, spec)
  if template == nil then
    return
  end
  local rel, notice = M.create_titled(run, title, template ~= "" and template or nil, folder)
  -- Saved before opening, so a failed editor doesn't lose the pick.
  if asked then
    remember(run, folder)
  end
  ui.open(run, rel, ctx)
  if notice then
    error(notice, 0)
  end
end

return M
