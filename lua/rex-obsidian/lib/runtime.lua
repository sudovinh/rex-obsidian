-- Loads everything one action run needs: environment, state, vault, vault settings.
local config = require("rex-obsidian.lib.config")
local dates = require("rex-obsidian.lib.dates")
local fs = require("rex-obsidian.lib.fs")
local paths = require("rex-obsidian.lib.paths")
local settings = require("rex-obsidian.lib.settings")
local ui = require("rex-obsidian.lib.ui")
local vaults = require("rex-obsidian.lib.vaults")

local M = {}

M.NO_VAULT = "no vault configured"
M.NO_EDITOR = "no editor configured"

local SETTINGS_FILES = {
  "core-plugins.json",
  "daily-notes.json",
  "templates.json",
  "app.json",
  "community-plugins.json",
  "plugins/periodic-notes/data.json",
  "plugins/templater-obsidian/data.json",
  "plugins/quickadd/data.json",
}

-- `env` output is KEY=VALUE per line; a line without a key continues the previous value.
local function parse_env(text)
  local env, last = {}, nil
  for line in text:gmatch("([^\n]*)\n?") do
    local key, value = line:match("^([%a_][%w_]*)=(.*)$")
    if key then
      env[key], last = value, key
    elseif last and line ~= "" then
      env[last] = env[last] .. "\n" .. line
    end
  end
  return env
end

-- The server's environment and OS name, read once per run.
function M.system()
  local res, err = fs.exec({ "env" }, 5)
  if not res or res.code ~= 0 then
    return nil, "Could not read the environment: " .. tostring(err or res.stderr)
  end
  local env = parse_env(res.stdout)
  if not env.HOME or env.HOME == "" then
    return nil, "HOME is not set on this machine."
  end
  local uname = fs.exec({ "uname", "-s" }, 5)
  local os_name = uname and uname.code == 0 and uname.stdout:match("%S+") or nil
  return { env = env, os_name = os_name }
end

-- Returns the decoded state (empty when there is no file), or an empty one plus an
-- error when the file exists but can't be used (bad JSON or a newer version).
function M.read_state(env)
  local file = config.state_path(env)
  local empty = { version = 1, vaults = {} }
  if not fs.exists(file) then
    return empty
  end
  local state, err = config.decode_state(fs.read_json(file), env.HOME)
  if not state then
    rex.log("warn", "rex-obsidian: ignoring " .. file .. ": " .. err)
    return empty, "Could not read " .. file .. ": " .. err .. ". Fix or remove it."
  end
  return state
end

-- Vaults Obsidian knows about on this machine, de-duplicated by path.
function M.known_vaults(sys)
  local list, seen = {}, {}
  for _, file in ipairs(vaults.locations(sys.env, sys.os_name)) do
    for _, v in ipairs(vaults.parse(fs.read_json(file))) do
      if not seen[v.path] then
        seen[v.path] = true
        list[#list + 1] = v
      end
    end
  end
  return list
end

function M.read_settings(vault_path)
  local files = {}
  for _, name in ipairs(SETTINGS_FILES) do
    files[name] = fs.read_json(vault_path .. "/.obsidian/" .. name)
  end
  return files
end

local function has_value(t)
  return type(t) == "table" and next(t) ~= nil
end

-- setup{ daily } wins as a whole over the daily settings saved for this vault.
function M.overrides(opts, saved_daily)
  local daily = has_value(opts.daily) and opts.daily or saved_daily
  return { daily = daily, templates = opts.templates }
end

function M.load(opts, vault_name, sys)
  local err
  if not sys then
    sys, err = M.system()
    if not sys then
      return nil, err
    end
  end
  local state
  state, err = M.read_state(sys.env)
  if err then
    return nil, err
  end
  local eff = config.effective(opts, state)
  if #eff.vaults == 0 then
    return nil, M.NO_VAULT
  end
  local v
  v, err = config.vault(eff, vault_name)
  if not v then
    return nil, err
  end
  local path = paths.normalize(paths.expand(v.path, sys.env.HOME))
  if not fs.is_dir(path) then
    return nil, "Vault not found at " .. path .. " on this machine"
  end
  if not eff.editor then
    return nil, M.NO_EDITOR
  end
  -- Saved per-vault settings only apply to vaults from the state file.
  local saved_daily = not opts.vaults and v.daily or nil
  return {
    opts = opts,
    state = state,
    eff = eff,
    vault = { name = v.name, path = path, id = vaults.id_for(M.known_vaults(sys), path) },
    settings = settings.resolve(M.read_settings(path), M.overrides(opts, saved_daily)),
    now = dates.now(),
    env = sys.env,
    os_name = sys.os_name,
  }
end

-- Like load, but asks for what is missing first (a vault, an editor). Returns nil if cancelled.
function M.ensure(opts, ctx, vault_name)
  local sys, err = M.system()
  if not sys then
    error(err, 0)
  end
  local run
  run, err = M.load(opts, vault_name, sys)
  if run then
    return run
  end
  if err ~= M.NO_VAULT and err ~= M.NO_EDITOR then
    error(err, 0)
  end
  if ui.headless(ctx) then
    if err == M.NO_VAULT then
      error("No vault is configured. Run Obsidian: Set Up.", 0)
    end
    error(
      "No editor is set. Run Obsidian: " .. (opts.vaults and "Set Editor" or "Set Up") .. ".",
      0
    )
  end
  -- Required here: both modules require this one.
  local done
  if opts.vaults then
    done = require("rex-obsidian.lib.cmd.editor").run(opts, ctx, {})
  else
    done = require("rex-obsidian.lib.cmd.setup").run(opts, ctx, sys)
  end
  if not done then
    return nil
  end
  run, err = M.load(opts, vault_name, sys)
  if not run then
    error(err, 0)
  end
  return run
end

return M
