-- Validates setup{} options and handles the state file shape. Pure: no io.
local paths = require("rex-obsidian.lib.paths")

local M = {}

local STATE_VERSION = 1
local EPS = 1e-9

local function is_list(v)
  if type(v) ~= "table" then
    return false
  end
  local n = 0
  for _ in pairs(v) do
    n = n + 1
  end
  return n == #v
end

local function nonempty(v)
  return type(v) == "string" and v ~= ""
end

local function is_heading(v)
  if type(v) ~= "string" then
    return false
  end
  local hashes = v:match("^%s*(#+)%s+%S")
  return hashes ~= nil and #hashes <= 6
end

local function is_string_list(v)
  if not is_list(v) or #v == 0 then
    return false
  end
  for _, s in ipairs(v) do
    if type(s) ~= "string" then
      return false
    end
  end
  return true
end

local function is_float(v)
  if not is_list(v) or #v ~= 4 then
    return false
  end
  for _, n in ipairs(v) do
    if type(n) ~= "number" or n < 0 or n > 1 then
      return false
    end
  end
  return v[1] + v[3] <= 1 + EPS and v[2] + v[4] <= 1 + EPS
end

local function is_positive_int(v)
  return type(v) == "number" and v >= 1 and v == math.floor(v)
end

local function is_vaults(v)
  if not is_list(v) then
    return false
  end
  local seen = {}
  for _, e in ipairs(v) do
    if type(e) ~= "table" or not nonempty(e.name) or not nonempty(e.path) or seen[e.name] then
      return false
    end
    seen[e.name] = true
  end
  return true
end

local function one_of(a, b)
  return function(v)
    return v == a or v == b
  end
end

local function is_string(v)
  return type(v) == "string"
end

local function is_bool(v)
  return type(v) == "boolean"
end

local function is_format(v)
  return type(v) == "string" and v:find("{{text}}", 1, true) ~= nil
end

-- Each field: { check, message, default (nil allowed) }.
local FLOAT_MSG = "must be { x, y, w, h }, numbers from 0 to 1, fitting the screen"
local HEADING_MSG = "must be a Markdown heading like '## Log'"

-- A Markdown note path, not empty or a folder; a leading "/" is the vault root.
-- "daily" passes as a note path too.
local function is_target(v)
  if type(v) ~= "string" then
    return false
  end
  local path = v:gsub("^/+", "")
  return path ~= "" and path:sub(-1) ~= "/" and paths.is_markdown(path)
end

local CAPTURE = {
  target = { is_target, 'must be "daily" or a Markdown note path', "daily" },
  heading = { is_heading, HEADING_MSG },
  position = { one_of("end", "start"), "must be end or start", "end" },
  format = { is_format, "must be a string containing {{text}}", "- {{time}} {{text}}" },
}

local SCHEMA = {
  vaults = { is_vaults, "must be a list of { name, path } with unique names" },
  editor = { is_string_list, "must be a non-empty list of strings" },
  open_in = {
    function(v)
      return v == "float" or v == "split" or v == "tab"
    end,
    "must be float, split, or tab",
    "float",
  },
  float = { is_float, FLOAT_MSG, { 0.1, 0.1, 0.8, 0.8 } },
  capture = CAPTURE,
  daily = {
    folder = { is_string, "must be a string" },
    format = { is_string, "must be a string" },
    template = { is_string, "must be a string" },
    quickadd = { is_string, "must be a string" },
  },
  templates = { is_string, "must be a string" },
  save_output = {
    lines = { is_positive_int, "must be a positive integer", 200 },
    folder = { is_string, "must be a string" },
  },
  quickadd = { is_bool, "must be a boolean", true },
  choose_location = { is_bool, "must be a boolean", true },
}

local function copy(v)
  if type(v) ~= "table" then
    return v
  end
  local out = {}
  for k, x in pairs(v) do
    out[k] = copy(x)
  end
  return out
end

local function sorted_keys(t)
  local keys = {}
  for k in pairs(t) do
    keys[#keys + 1] = tostring(k)
  end
  table.sort(keys)
  return keys
end

-- Fields are leaf specs (array part set) or nested sections (table of leaf specs).
local function is_leaf(spec)
  return type(spec[1]) == "function"
end

local function check_section(schema, given, prefix, log, collect)
  local out = {}
  for _, key in ipairs(sorted_keys(given)) do
    if schema[key] == nil and not (prefix == "" and key == "actions") then
      log("warn", "unknown option '" .. prefix .. key .. "'")
    end
  end
  for _, key in ipairs(sorted_keys(schema)) do
    local spec, value = schema[key], given[key]
    if is_leaf(spec) then
      local ok, msg, default = spec[1], spec[2], spec[3]
      if value ~= nil and ok(value) then
        out[key] = copy(value)
      else
        if value ~= nil then
          log("error", prefix .. key .. " " .. msg)
        end
        out[key] = copy(default)
      end
    else
      local sub = type(value) == "table" and value or {}
      if value ~= nil and type(value) ~= "table" then
        log("error", prefix .. key .. " must be a table")
      end
      out[key] = check_section(spec, sub, prefix .. key .. ".", log, collect)
    end
  end
  return out
end

local function action_error(name, msg)
  return "action '" .. tostring(name) .. "': " .. msg
end

-- Returns the first problem in a table of optional leaf fields, or nil.
local function field_problem(schema, given, label)
  for _, key in ipairs(sorted_keys(given)) do
    local spec = schema[key]
    if spec == nil then
      return "unknown " .. label .. " option '" .. key .. "'"
    elseif not spec[1](given[key]) then
      return label .. "." .. key .. " " .. spec[2]
    end
  end
end

local ACTION_KINDS = {
  capture = function(v)
    return type(v) == "table" and field_problem(CAPTURE, v, "capture")
  end,
  new = function(v)
    local schema = {
      folder = { is_string, "must be a string" },
      template = { is_string, "must be a string" },
    }
    return type(v) == "table" and field_problem(schema, v, "new")
  end,
  quickadd = function(v)
    if not nonempty(v) then
      return "quickadd must be a non-empty string"
    end
  end,
}

local function validate_action(a)
  if type(a) ~= "table" then
    return nil, "action must be a table"
  end
  local name = a.name
  if type(name) ~= "string" or not name:match("^[a-z0-9_]+$") then
    return nil, action_error(name, "name must match [a-z0-9_]+")
  end
  if name:sub(1, 9) == "obsidian_" then
    return nil, "action name '" .. name .. "' is reserved; pick a name without the obsidian_ prefix"
  end
  if not nonempty(a.title) then
    return nil, action_error(name, "title must be a non-empty string")
  end
  if a.vault ~= nil and not nonempty(a.vault) then
    return nil, action_error(name, "vault must be a non-empty string")
  end
  local kind
  for _, k in ipairs({ "capture", "new", "quickadd" }) do
    if a[k] ~= nil then
      if kind then
        return nil, action_error(name, "needs exactly one of capture, new, quickadd")
      end
      kind = k
    end
  end
  if not kind then
    return nil, action_error(name, "needs exactly one of capture, new, quickadd")
  end
  if type(a[kind]) ~= "table" and kind ~= "quickadd" then
    return nil, action_error(name, kind .. " must be a table")
  end
  local problem = ACTION_KINDS[kind](a[kind])
  if problem then
    return nil, action_error(name, problem)
  end
  return copy({ name = name, title = a.title, vault = a.vault, [kind] = a[kind] })
end

local ACTION_KEYS = { name = 1, title = 1, vault = 1, capture = 1, new = 1, quickadd = 1 }

local function warn_unknown_action_keys(a, i, log)
  if type(a) ~= "table" then
    return
  end
  for _, key in ipairs(sorted_keys(a)) do
    if not ACTION_KEYS[key] then
      log("warn", "unknown option 'actions[" .. i .. "]." .. key .. "'")
    end
  end
end

local function validate_actions(list, log)
  local out = {}
  if list == nil then
    return out
  end
  if not is_list(list) then
    log("error", "actions must be a list")
    return out
  end
  local seen = {}
  for i, a in ipairs(list) do
    warn_unknown_action_keys(a, i, log)
    local action, err = validate_action(a)
    if action and seen[action.name] then
      action, err = nil, action_error(action.name, "duplicate name")
    end
    if action then
      seen[action.name] = true
      out[#out + 1] = action
    else
      log("error", err)
    end
  end
  return out
end

-- Vault-relative values: "/" means the vault root, as in Obsidian.
local function strip_root(t, keys)
  for _, key in ipairs(keys) do
    if type(t[key]) == "string" then
      t[key] = t[key]:gsub("^/+", "")
    end
  end
end

local function strip_roots(out)
  strip_root(out, { "templates" })
  strip_root(out.daily, { "folder", "template" })
  strip_root(out.save_output, { "folder" })
  strip_root(out.capture, { "target" })
  for _, a in ipairs(out.actions) do
    strip_root(a.new or {}, { "folder", "template" })
    strip_root(a.capture or {}, { "target" })
  end
end

function M.validate(opts, log)
  local given = type(opts) == "table" and opts or {}
  local out = check_section(SCHEMA, given, "", log)
  out.actions = validate_actions(given.actions, log)
  strip_roots(out)
  if out.vaults and #out.vaults == 0 then
    out.vaults = nil
  end
  return out
end

function M.state_path(env)
  local function set(v)
    return v ~= nil and v ~= ""
  end
  local dir
  if set(env.REX_CONFIG) then
    dir = env.REX_CONFIG:match("^(.*)/[^/]*$") or "."
    if dir == "" then
      dir = "/"
    end
  elseif set(env.XDG_CONFIG_HOME) then
    dir = env.XDG_CONFIG_HOME .. "/rex"
  else
    dir = env.HOME .. "/.config/rex"
  end
  return dir:gsub("/+$", "") .. "/rex-obsidian.json"
end

local DAILY_KEYS = { "folder", "format", "quickadd" }

-- Known fields must be strings; unknown ones are kept for newer versions.
local function clean_daily(t)
  if type(t) ~= "table" then
    return nil
  end
  local out = copy(t)
  for _, key in ipairs(DAILY_KEYS) do
    if type(out[key]) ~= "string" then
      out[key] = nil
    end
  end
  return next(out) ~= nil and out or nil
end

-- Entries keep an optional per-vault daily = { folder, format, quickadd }, plus any
-- fields this version doesn't know.
-- Valid vault entries. With home, ~ paths are expanded (reading) or paths under home are
-- written as ~ (writing), so the state file works on any machine with the same layout.
local function clean_vaults(list, home, map)
  local out = {}
  for _, v in ipairs(type(list) == "table" and list or {}) do
    if type(v) == "table" and nonempty(v.name) and nonempty(v.path) then
      local entry = copy(v)
      entry.daily = clean_daily(v.daily)
      if home and map then
        entry.path = map(entry.path, home)
      end
      out[#out + 1] = entry
    end
  end
  return out
end

local function expand(p, home)
  return paths.normalize(paths.expand(p, home))
end

-- A hand-edited file can repeat a name; later ones get " 2", " 3", ... like Set Up.
local function unique_names(vaults)
  local taken, seen = {}, {}
  for _, v in ipairs(vaults) do
    taken[v.name] = true
  end
  for _, v in ipairs(vaults) do
    if seen[v.name] then
      local n = 2
      while taken[v.name .. " " .. n] do
        n = n + 1
      end
      v.name = v.name .. " " .. n
      taken[v.name] = true
    end
    seen[v.name] = true
  end
  return vaults
end

local function has_name(vaults, name)
  for _, v in ipairs(vaults) do
    if v.name == name then
      return true
    end
  end
  return false
end

local STATE_KEYS =
  { version = true, default = true, vaults = true, editor = true, last_folders = true }

-- New Note's last folder per vault path. map turns keys into or out of ~ form.
local function clean_last_folders(tbl, home, map)
  local out = {}
  if type(tbl) == "table" then
    for k, v in pairs(tbl) do
      if nonempty(k) and type(v) == "string" then
        out[home and map and map(k, home) or k] = v
      end
    end
  end
  return out
end

-- Keys this version doesn't know, kept so rewriting the file doesn't drop them.
local function extra_keys(tbl)
  local out
  for k, v in pairs(tbl) do
    if not STATE_KEYS[k] then
      out = out or {}
      out[k] = copy(v)
    end
  end
  return out
end

-- home (optional) expands ~ in vault paths.
function M.decode_state(tbl, home)
  if type(tbl) ~= "table" then
    return nil, "it is not a JSON object"
  end
  if type(tbl.version) ~= "number" then
    return nil, "it has no version number"
  end
  if tbl.version > STATE_VERSION then
    return nil, "it is from a newer version (" .. tbl.version .. ")"
  end
  local vaults = unique_names(clean_vaults(tbl.vaults, home, expand))
  local default = nonempty(tbl.default) and tbl.default or nil
  if default and not has_name(vaults, default) then
    default = nil
  end
  return {
    version = STATE_VERSION,
    default = default,
    vaults = vaults,
    editor = is_string_list(tbl.editor) and copy(tbl.editor) or nil,
    last_folders = clean_last_folders(tbl.last_folders, home, expand),
    extra = extra_keys(tbl),
  }
end

-- home (optional) writes vault paths under it as ~/...
function M.encode_state(state, home)
  local out = copy(state.extra) or {}
  out.version = STATE_VERSION
  out.default = state.default
  out.vaults = clean_vaults(state.vaults, home, paths.collapse)
  out.editor = state.editor and copy(state.editor) or nil
  local last = clean_last_folders(state.last_folders, home, paths.collapse)
  out.last_folders = next(last) and last or nil
  return out
end

function M.effective(opts, state)
  state = state or {}
  local vaults, default
  if opts.vaults then
    vaults = copy(opts.vaults)
    default = vaults[1].name
  else
    vaults = clean_vaults(state.vaults)
    default = state.default
  end
  return { vaults = vaults, default = default, editor = opts.editor or state.editor }
end

function M.add_vault(state, name, path)
  local out = {
    version = STATE_VERSION,
    default = state.default,
    editor = state.editor,
    vaults = {},
    last_folders = copy(state.last_folders),
    extra = copy(state.extra),
  }
  local entry = {}
  for _, v in ipairs(state.vaults or {}) do
    if v.path ~= path and v.name ~= name then
      out.vaults[#out.vaults + 1] = copy(v)
    else
      if v.path == path then
        entry = copy(v)
      end
      if v.name == out.default then
        out.default = name
      end
    end
  end
  entry.name, entry.path = name, path
  out.vaults[#out.vaults + 1] = entry
  out.default = out.default or name
  return out
end

function M.vault(eff, name)
  local want = name or eff.default or (eff.vaults[1] and eff.vaults[1].name)
  if not want then
    return nil, "No vault is configured. Run Obsidian: Set Up."
  end
  for _, v in ipairs(eff.vaults) do
    if v.name == want then
      return v
    end
  end
  return nil, "No vault named '" .. want .. "'."
end

return M
