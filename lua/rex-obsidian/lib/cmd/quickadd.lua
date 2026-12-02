-- Hands QuickAdd choices to Obsidian through its obsidian://quickadd URI.
local config = require("rex-obsidian.lib.config")
local fs = require("rex-obsidian.lib.fs")
local paths = require("rex-obsidian.lib.paths")
local quickadd = require("rex-obsidian.lib.quickadd")
local runtime = require("rex-obsidian.lib.runtime")
local ui = require("rex-obsidian.lib.ui")
local vaults = require("rex-obsidian.lib.vaults")

local M = {}

M.UNREACHABLE = "QuickAdd needs Obsidian on this machine"
M.DISABLED = "QuickAdd is turned off in setup{}."
M.MISSING = "QuickAdd is not installed in this vault."
M.UNREADABLE = "Could not read QuickAdd settings in this vault."
M.CLI = "QuickAdd needs a Rex app to pick from; pass choice=... or run it from the palette."

local TITLE = "Obsidian: QuickAdd"

local OPENERS = { Darwin = "open", Linux = "xdg-open", FreeBSD = "xdg-open" }

local function installed(name)
  local res = fs.exec({ "sh", "-c", 'command -v "$1"', "_", name }, 5)
  return res ~= nil and res.code == 0
end

local function set(v)
  return v ~= nil and v ~= ""
end

local function has_quickadd(path)
  local list = fs.read_json(path .. "/.obsidian/community-plugins.json")
  if type(list) == "table" then
    for _, id in ipairs(list) do
      if id == "quickadd" then
        return true
      end
    end
  end
  return false
end

-- Whether any configured vault has the QuickAdd plugin turned on. When that can't be
-- read, the action stays visible rather than disappearing for no clear reason.
function M.available(opts)
  local sys = runtime.system()
  if not sys then
    return true
  end
  local state, err = runtime.read_state(sys.env)
  if err then
    return true
  end
  for _, v in ipairs(config.effective(opts, state).vaults) do
    if has_quickadd(paths.normalize(paths.expand(v.path, sys.env.HOME))) then
      return true
    end
  end
  return false
end

-- Whether the palette shows QuickAdd; set by setup(), nil until then.
M.shown = nil

-- Reloads Rex's config when a vault change flips whether QuickAdd should show.
function M.refresh(opts)
  if M.shown == nil or opts.quickadd == false or M.available(opts) == M.shown then
    return
  end
  -- A failed call returns nil and the server's message; older Rex has no rex.call.
  local ok, err
  if type(rex.call) == "function" then
    ok, err = rex.call("server.config_reload", {})
  else
    err = "rex.call is not available"
  end
  if not ok then
    rex.log("warn", "rex-obsidian: run rex config reload to update QuickAdd: " .. tostring(err))
  end
end

local function vault_id(run)
  return run.vault.id or vaults.id_for(runtime.known_vaults(run), run.vault.path)
end

-- Whether a URI can reach Obsidian here. Returns false and a reason if not.
function M.reachable(run)
  local opener = OPENERS[run.os_name or ""]
  if not opener then
    return false, "unsupported system " .. tostring(run.os_name)
  end
  if opener == "xdg-open" and not (set(run.env.DISPLAY) or set(run.env.WAYLAND_DISPLAY)) then
    return false, "no DISPLAY or WAYLAND_DISPLAY"
  end
  if not installed(opener) then
    return false, opener .. " is not installed"
  end
  if not vault_id(run) then
    return false, "Obsidian does not list this vault"
  end
  return true
end

local function require_reachable(run)
  local yes, why = M.reachable(run)
  if not yes then
    rex.log("warn", "rex-obsidian: QuickAdd unavailable: " .. why)
    error(M.UNREACHABLE, 0)
  end
end

-- values is a list of { name, value } pairs passed as value-<name>.
function M.open(run, name, values)
  require_reachable(run)
  local opener = OPENERS[run.os_name]
  local vault = vault_id(run) or paths.basename(run.vault.path)
  local uri = quickadd.uri(vault, name, values)
  if opener == "xdg-open" then
    -- Detached: xdg-open can wait on a cold start, and Rex kills it when the action ends.
    -- It fails fast when nothing handles obsidian://, so a short wait catches that.
    local handle, err = rex.exec.start({ opener, uri }, { detach = true })
    if not handle then
      error("Could not open Obsidian: " .. tostring(err), 0)
    end
    local res = handle:wait(2)
    if res and res.code ~= 0 then
      error(
        "Could not open Obsidian: xdg-open exited " .. tostring(res.code) .. ": " .. res.stderr,
        0
      )
    end
    return
  end
  local res, err = fs.exec({ opener, uri }, 5)
  if not res or res.code ~= 0 then
    error("Could not open Obsidian: " .. tostring(err or res.stderr), 0)
  end
end

local function not_found(name)
  return "QuickAdd choice '" .. name .. "' not found"
end

-- The vault's choice tree; logs names the URI can't tell apart.
local function load_tree(run)
  local file = run.vault.path .. "/.obsidian/plugins/quickadd/data.json"
  if not fs.exists(file) then
    error(M.MISSING, 0)
  end
  local data = fs.read_json(file)
  if not data then
    error(M.UNREADABLE, 0)
  end
  local tree = quickadd.choices(data)
  local dups = quickadd.duplicates(tree)
  if #dups > 0 then
    rex.log(
      "warn",
      "rex-obsidian: QuickAdd choices share names, Obsidian runs the first of each: "
        .. table.concat(dups, ", ")
    )
  end
  return tree
end

local function pick(list, title)
  if #list == 0 then
    error("No QuickAdd choices to pick from.", 0)
  end
  -- Names can repeat within a list and Rex needs unique ids, so ids are positions.
  local items = {}
  for i, choice in ipairs(list) do
    items[i] = {
      id = tostring(i),
      title = choice.name,
      detail = choice.type,
      icon = choice.type == "Multi" and "folder" or nil,
    }
  end
  local id = ui.pick({ title = title, items = items })
  if id == nil then
    return nil
  end
  local choice = list[tonumber(id)]
  if not choice then
    error(not_found(tostring(id)), 0)
  end
  return choice
end

-- Steps into Multi choices until a runnable one is picked. Nil if cancelled.
local function leaf(choice, ctx)
  while choice and choice.type == "Multi" do
    if ui.headless(ctx) then
      error("QuickAdd choice '" .. choice.name .. "' is a group; pass one of its choices.", 0)
    end
    choice = pick(choice.choices, TITLE .. ": " .. choice.name)
  end
  return choice
end

-- Named values as { name, value } pairs, from value_<name> args or prompts.
local function ask_values(choice, ctx, args)
  local values = {}
  for _, name in ipairs(quickadd.named_values(choice)) do
    local value = args["value_" .. name]
    if value == nil then
      if ui.headless(ctx) then
        error(
          "Pass value_" .. name .. "=... to run " .. choice.name .. " from the command line.",
          0
        )
      end
      value = ui.input({ title = TITLE .. ": " .. name, placeholder = name })
      if value == nil then
        return nil
      end
    end
    values[#values + 1] = { name, tostring(value) }
  end
  return values
end

local function hand_off(run, choice, ctx, args)
  local values = ask_values(choice, ctx, args)
  if values then
    M.open(run, choice.name, values)
  end
end

local function load(opts, ctx, vault_name)
  if opts.quickadd == false then
    error(M.DISABLED, 0)
  end
  local run = runtime.ensure(opts, ctx, vault_name)
  if not run then
    return nil
  end
  return run, load_tree(run)
end

-- Picker over the vault's choices. args.choice skips it; args.value_<name> skips prompts.
function M.run(opts, ctx, args)
  args = args or {}
  if opts.quickadd == false then
    error(M.DISABLED, 0)
  end
  if ui.headless(ctx) and not args.choice then
    error(M.CLI, 0)
  end
  local run, tree = load(opts, ctx, nil)
  if not run then
    return
  end
  local choice
  if args.choice then
    -- Untyped CLI args turn choice=2026 into a number.
    local name = tostring(args.choice)
    choice = quickadd.find(tree, name)
    if not choice then
      error(not_found(name), 0)
    end
  end
  require_reachable(run)
  choice = leaf(choice or pick(tree, TITLE), ctx)
  if choice then
    hand_off(run, choice, ctx, args)
  end
end

-- Runs one choice by name, for custom quickadd actions. args.value_<name> skips prompts.
function M.run_named(opts, ctx, name, vault_name, args)
  local run, tree = load(opts, ctx, vault_name)
  if not run then
    return
  end
  local choice = quickadd.find(tree, name)
  if not choice then
    error(not_found(name), 0)
  end
  require_reachable(run)
  choice = leaf(choice, ctx)
  if choice then
    hand_off(run, choice, ctx, args or {})
  end
end

return M
