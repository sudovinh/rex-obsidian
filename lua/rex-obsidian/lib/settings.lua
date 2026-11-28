-- Resolves vault settings from decoded .obsidian JSON tables. Pure: no io.
local paths = require("rex-obsidian.lib.paths")

local M = {}

local DEFAULT_DATE = "YYYY-MM-DD"
local DEFAULT_TIME = "HH:mm"

local function contains(list, id)
  for _, v in ipairs(list) do
    if v == id then
      return true
    end
  end
  return false
end

-- core-plugins.json is a list of enabled ids (older) or an id -> boolean map (newer).
-- An explicit entry wins. Otherwise Obsidian's default applies (Daily notes and Templates
-- are on), which we detect by the plugin's settings file existing.
local function core_enabled(core, id, settings_file)
  if type(core) == "table" then
    if core[1] ~= nil then
      return contains(core, id)
    end
    if core[id] ~= nil then
      return core[id] == true
    end
  end
  return type(settings_file) == "table"
end

local function community_enabled(files, id)
  local list = files["community-plugins.json"]
  return type(list) == "table" and contains(list, id)
end

local function nonempty(s)
  if type(s) == "string" and s ~= "" then
    return s
  end
  return nil
end

-- Obsidian writes "/" for the vault root and accepts "/Folder"; paths here are relative.
local function vault_path(s)
  return type(s) == "string" and nonempty((s:gsub("^/+", ""))) or nil
end

local function daily_from(t, source)
  t = type(t) == "table" and t or {}
  local template = vault_path(t.template)
  return {
    folder = vault_path(t.folder) or "",
    format = nonempty(t.format) or DEFAULT_DATE,
    template = template and paths.with_md(template),
    quickadd = nonempty(t.quickadd),
    source = source,
  }
end

local function has_daily_override(t)
  if type(t) ~= "table" then
    return false
  end
  for _, key in ipairs({ "folder", "format", "template", "quickadd" }) do
    if nonempty(t[key]) then
      return true
    end
  end
  return false
end

local function resolve_daily(files, core, override)
  if has_daily_override(override) then
    return daily_from(override, "setup")
  end
  if core_enabled(core, "daily-notes", files["daily-notes.json"]) then
    return daily_from(files["daily-notes.json"], "core")
  end
  if community_enabled(files, "periodic-notes") then
    local data = files["plugins/periodic-notes/data.json"]
    local daily = type(data) == "table" and data.daily
    if type(daily) == "table" and daily.enabled ~= false then
      return daily_from(daily, "periodic")
    end
  end
  return daily_from(nil, "default")
end

local function resolve_templates_folder(files, core, override, templater, quickadd)
  if override then
    return override
  end
  if core_enabled(core, "templates", files["templates.json"]) then
    local folder = vault_path((files["templates.json"] or {}).folder)
    if folder then
      return folder
    end
  end
  if templater then
    local folder =
      vault_path((files["plugins/templater-obsidian/data.json"] or {}).templates_folder)
    if folder then
      return folder
    end
  end
  if quickadd then
    local paths_list = (files["plugins/quickadd/data.json"] or {}).templateFolderPaths
    if type(paths_list) == "table" then
      return vault_path(paths_list[1])
    end
  end
  return nil
end

function M.resolve(files, overrides)
  overrides = overrides or {}
  local core = files["core-plugins.json"]
  local templater = community_enabled(files, "templater-obsidian")
  local quickadd = community_enabled(files, "quickadd")
  local tpl = core_enabled(core, "templates", files["templates.json"]) and files["templates.json"]
    or {}
  local app = files["app.json"] or {}
  local in_folder = app.newFileLocation == "folder"
  return {
    daily = resolve_daily(files, core, overrides.daily),
    templates_folder = resolve_templates_folder(
      files,
      core,
      vault_path(overrides.templates),
      templater,
      quickadd
    ),
    date_format = nonempty(tpl.dateFormat) or DEFAULT_DATE,
    time_format = nonempty(tpl.timeFormat) or DEFAULT_TIME,
    new_file = {
      location = in_folder and "folder" or "root",
      folder = in_folder and vault_path(app.newFileFolderPath) or "",
    },
    ignore = type(app.userIgnoreFilters) == "table" and app.userIgnoreFilters or {},
    quickadd = quickadd,
    templater = templater,
  }
end

return M
