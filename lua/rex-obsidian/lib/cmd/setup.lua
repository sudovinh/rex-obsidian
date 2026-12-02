-- Onboarding: pick a vault, an editor, daily note settings, then save the state file.
local config = require("rex-obsidian.lib.config")
local editor_lib = require("rex-obsidian.lib.editor")
local fs = require("rex-obsidian.lib.fs")
local paths = require("rex-obsidian.lib.paths")
local quickadd = require("rex-obsidian.lib.quickadd")
local runtime = require("rex-obsidian.lib.runtime")
local settings = require("rex-obsidian.lib.settings")
local ui = require("rex-obsidian.lib.ui")

local M = {}

local TITLE = "Obsidian: Set Up"

local function trim(s)
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function vault_items(state, sys)
  local saved = {}
  for _, v in ipairs(state.vaults) do
    saved[v.path] = true
  end
  local items, seen = {}, {}
  local function add(name, path)
    if not seen[path] then
      seen[path] = true
      items[#items + 1] = {
        id = path,
        title = name,
        subtitle = path,
        icon = "folder",
        detail = saved[path] and "saved" or nil,
      }
    end
  end
  for _, v in ipairs(state.vaults) do
    add(v.name, v.path)
  end
  for _, v in ipairs(runtime.known_vaults(sys)) do
    add(v.name, v.path)
  end
  return items
end

local function ask_vault_once(state, sys)
  local answer = ui.pick({
    title = TITLE .. ": Vault",
    placeholder = "Pick a vault or type a folder path",
    items = vault_items(state, sys),
    allow_other = true,
  })
  if answer == nil then
    return nil
  end
  local path = answer
  if type(answer) == "table" then
    path = paths.expand(trim(answer.text or ""), sys.env.HOME)
    if path == "" then
      return nil
    end
    if path:sub(1, 1) ~= "/" then
      error("Type a full folder path, such as ~/notes.", 0)
    end
  end
  path = paths.normalize(path)
  if not fs.is_dir(path) then
    error("No folder at " .. path, 0)
  end
  if not fs.is_dir(path .. "/.obsidian") then
    local ok = ui.pick({
      title = TITLE .. ": Not an Obsidian vault",
      items = {
        { id = "use", title = "Use it anyway", subtitle = path },
        { id = "back", title = "Pick another folder" },
      },
    })
    if ok == nil then
      return nil
    elseif ok == "back" then
      return nil, true
    end
  end
  return path
end

-- Asks until the folder is accepted; nil if cancelled.
local function ask_vault(state, sys)
  while true do
    local path, again = ask_vault_once(state, sys)
    if not again then
      return path
    end
  end
end

-- Reuses the saved name for a known path; otherwise the folder name, made unique.
local function vault_name(state, path)
  local taken = {}
  for _, v in ipairs(state.vaults) do
    if v.path == path then
      return v.name
    end
    taken[v.name] = true
  end
  local base = paths.basename(path)
  if base == "" then
    base = "vault"
  end
  local name, n = base, 1
  while taken[name] do
    n = n + 1
    name = base .. " " .. n
  end
  return name
end

M.split = editor_lib.split

-- Runnable choices (Multi folders are flattened), unique by name, in tree order.
local function choice_items(tree, items, seen, parent)
  for _, choice in ipairs(tree) do
    if choice.choices then
      choice_items(choice.choices, items, seen, choice.name)
    elseif not seen[choice.name] then
      seen[choice.name] = true
      items[#items + 1] = { id = choice.name, subtitle = parent, detail = choice.type }
    end
  end
  return items
end

-- Returns the new daily table (false for defaults), or nil if cancelled.
local function ask_daily(items)
  local options = {
    { id = "defaults", title = "Use defaults (vault root, YYYY-MM-DD)" },
    { id = "custom", title = "Set folder and format…" },
  }
  if #items > 0 then
    options[#options + 1] = { id = "quickadd", title = "Run a QuickAdd choice" }
  end
  local how = ui.pick({ title = TITLE .. ": Daily notes", items = options })
  if how == "defaults" then
    return false
  elseif how == "custom" then
    local folder = ui.input({ title = "Daily notes folder", placeholder = "Vault root" })
    if folder == nil then
      return nil
    end
    local format = ui.input({ title = "Daily note format", value = "YYYY-MM-DD" })
    if format == nil then
      return nil
    end
    folder = trim(folder):gsub("^/+", ""):gsub("/+$", "")
    format = trim(format)
    return { folder = folder, format = format ~= "" and format or "YYYY-MM-DD" }
  elseif how == "quickadd" then
    local name = ui.pick({ title = "QuickAdd choice for Today", items = items })
    return name and { quickadd = name } or nil
  end
  return nil
end

local function describe_daily(d)
  if d.quickadd then
    return "QuickAdd: " .. d.quickadd
  end
  return (d.folder ~= "" and d.folder or "vault root") .. ", " .. d.format
end

local function confirm(path, s, choice_count, editor_detail)
  local items = {
    { id = "save", title = "Save", subtitle = path, icon = "star" },
    { id = "editor", title = "Editor", icon = "document", detail = editor_detail },
    { id = "daily", title = "Daily notes", icon = "clock", detail = describe_daily(s.daily) },
    {
      id = "templates",
      title = "Templates folder",
      icon = "folder",
      detail = s.templates_folder or "none",
    },
    {
      id = "quickadd",
      title = "QuickAdd",
      icon = "gear",
      detail = s.quickadd and (choice_count .. " choices") or "not installed",
    },
    {
      id = "templater",
      title = "Templater",
      icon = "document",
      detail = s.templater and "Templater on" or "Templater off",
    },
  }
  while true do
    local answer = ui.pick({ title = TITLE .. ": Summary", confirm = "Save", items = items })
    if answer == nil then
      return false
    elseif answer == "save" then
      return true
    end
  end
end

-- Writes the state file. Returns true, or nil and an error.
function M.write(env, state)
  local file = config.state_path(env)
  local ok, err = fs.mkdir_p(paths.dirname(file))
  if ok then
    ok, err = fs.replace(file, rex.json.encode(config.encode_state(state, env.HOME)))
  end
  if not ok then
    return nil, "Could not save " .. file .. ": " .. tostring(err)
  end
  return true
end

-- Like write, but raises; also used by Switch Vault.
function M.save(env, state)
  local ok, err = M.write(env, state)
  if not ok then
    error(err, 0)
  end
end

-- Returns true once saved, nil if cancelled. sys is runtime.system(), read once per run.
function M.run(opts, ctx, sys)
  if opts.vaults then
    error("Vaults are set in init.lua; edit setup{} there.", 0)
  end
  if ui.headless(ctx or {}) then
    error("Set Up needs a Rex app; run it from the palette.", 0)
  end
  local err
  if not sys then
    sys, err = runtime.system()
    if not sys then
      error(err, 0)
    end
  end
  local state, state_err = runtime.read_state(sys.env)
  if state_err then
    error(state_err, 0)
  end

  local path = ask_vault(state, sys)
  if not path then
    return nil
  end
  -- setup{ editor } wins, so asking would save an editor that is never used.
  local editor, resolved = opts.editor, nil
  if not editor then
    editor, resolved = editor_lib.ask(sys.env, state.editor)
    if not editor then
      return nil
    end
  end

  local files = runtime.read_settings(path)
  local overrides = { daily = opts.daily, templates = opts.templates }
  local s = settings.resolve(files, overrides)
  local qa_on = s.quickadd and opts.quickadd ~= false
  local items = qa_on
      and choice_items(quickadd.choices(files["plugins/quickadd/data.json"]), {}, {})
    or {}
  -- Saved only when asked; a vault with its own daily settings drops any saved ones.
  local daily
  if s.daily.source == "default" then
    daily = ask_daily(items)
    if daily == nil then
      return nil
    end
    daily = daily or nil
    overrides.daily = daily
    s = settings.resolve(files, overrides)
  end
  s.quickadd = qa_on
  if not confirm(path, s, #items, editor_lib.describe(editor, resolved)) then
    return nil
  end

  local name = vault_name(state, path)
  state = config.add_vault(state, name, path)
  state.vaults[#state.vaults].daily = daily
  state.default = name
  if not opts.editor then
    state.editor = editor
  end
  M.save(sys.env, state)
  M.vaults_changed = true
  return true
end

return M
