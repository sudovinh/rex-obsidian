-- Set Editor: change the saved editor command without running Set Up again.
local editor_lib = require("rex-obsidian.lib.editor")
local runtime = require("rex-obsidian.lib.runtime")
local setup = require("rex-obsidian.lib.cmd.setup")
local ui = require("rex-obsidian.lib.ui")

local M = {}

-- Returns true once saved, nil if cancelled. args.editor sets it without prompting;
-- "$EDITOR" means the shell's.
function M.run(opts, ctx, args)
  if opts.editor then
    error("The editor is set in init.lua; edit setup{} there.", 0)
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
  local editor
  if args.editor ~= nil then
    editor = editor_lib.split(tostring(args.editor))
    if #editor == 0 then
      error("Set Editor needs a command; editor='$EDITOR' uses your shell's.", 0)
    end
  elseif ui.headless(ctx) then
    error("Set Editor needs editor=<command> when run from the command line.", 0)
  else
    editor = editor_lib.ask(sys.env, state.editor, "Obsidian: Set Editor")
    if editor == nil then
      return nil
    end
  end
  state.editor = editor
  setup.save(sys.env, state)
  return true
end

return M
