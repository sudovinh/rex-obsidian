-- Remove Vault: forget a saved vault. The vault's files are left alone.
local runtime = require("rex-obsidian.lib.runtime")
local setup = require("rex-obsidian.lib.cmd.setup")
local switch = require("rex-obsidian.lib.cmd.switch")
local ui = require("rex-obsidian.lib.ui")

local M = {}

local function ask(state, ctx, args)
  if args.vault then
    if not switch.saved(state, args.vault) then
      error("No saved vault named '" .. args.vault .. "'.", 0)
    end
    return args.vault
  end
  if ui.headless(ctx) then
    error("Remove Vault needs vault=<name> when run from the command line.", 0)
  end
  return ui.pick({ title = "Obsidian: Remove Vault", items = switch.items(state) })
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
  if #state.vaults == 0 then
    error("No vaults are saved.", 0)
  end
  local name = ask(state, ctx, args)
  if name == nil then
    return nil
  end
  local kept = {}
  for _, v in ipairs(state.vaults) do
    if v.name ~= name then
      kept[#kept + 1] = v
    end
  end
  state.vaults = kept
  if state.default == name or state.default == nil then
    state.default = kept[1] and kept[1].name or nil
  end
  setup.save(sys.env, state)
  setup.vaults_changed = true
  return true
end

return M
