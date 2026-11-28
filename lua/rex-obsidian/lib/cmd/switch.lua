-- Switch Vault: pick the default vault and save it to the state file.
local runtime = require("rex-obsidian.lib.runtime")
local setup = require("rex-obsidian.lib.cmd.setup")
local ui = require("rex-obsidian.lib.ui")

local M = {}

local ONE_VAULT = "Only one vault is set up. Run Obsidian: Set Up… to add another."

-- Pick items for the saved vaults; also used by Remove Vault.
function M.items(state)
  local default = state.default or state.vaults[1].name
  local list = {}
  for _, v in ipairs(state.vaults) do
    list[#list + 1] = {
      id = v.name,
      title = v.name,
      subtitle = v.path,
      icon = "folder",
      detail = v.name == default and "default" or nil,
    }
  end
  return list
end

function M.saved(state, name)
  for _, v in ipairs(state.vaults) do
    if v.name == name then
      return true
    end
  end
  return false
end

local function ask(state, ctx, args)
  if args.vault then
    if not M.saved(state, args.vault) then
      error("No saved vault named '" .. args.vault .. "'.", 0)
    end
    return args.vault
  end
  if ui.headless(ctx) then
    error("Switch Vault needs vault=<name> when run from the command line.", 0)
  end
  if #state.vaults == 1 then
    error(ONE_VAULT, 0)
  end
  return ui.pick({ title = "Obsidian: Switch Vault", items = M.items(state) })
end

-- Returns true once saved, nil if cancelled. args.vault picks without prompting.
function M.run(opts, ctx, args)
  args = args or {}
  if opts.vaults then
    error("Vaults are set in init.lua; edit setup{} there.", 0)
  end
  local sys, err = runtime.system()
  if not sys then
    error(err, 0)
  end
  local state
  state, err = runtime.read_state(sys.env)
  if err then
    error(err, 0)
  end
  if #state.vaults == 0 and not args.vault and not ui.headless(ctx) then
    return setup.run(opts, ctx, sys)
  end
  local name = ask(state, ctx, args)
  if name == nil then
    return nil
  end
  state.default = name
  setup.save(sys.env, state)
  return true
end

return M
