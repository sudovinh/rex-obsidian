-- Prompts and opening a note in a new pane.
local editor_lib = require("rex-obsidian.lib.editor")
local paths = require("rex-obsidian.lib.paths")

local M = {}

local QUIET = { cancelled = true, timeout = true }

-- Runs from `rex do` (origin cli, or api for a script's --action) fail instead of
-- prompting, since nobody may be at a Rex app to answer.
function M.headless(ctx)
  return ctx.origin == "cli" or ctx.origin == "api"
end

local function ask(fn, t)
  local value, why = fn(t)
  if value ~= nil or why == nil or QUIET[why] then
    return value
  end
  error(t.title .. ": " .. why, 0)
end

function M.input(t)
  return ask(rex.ui.input, t)
end

function M.pick(t)
  return ask(rex.ui.pick, t)
end

local DEFAULT_EDITOR = 'exec ${VISUAL:-${EDITOR:-vi}} "$1"'
-- Same, starting at line $2 when the editor takes "+LINE" (not after a trailing "--").
local DEFAULT_EDITOR_AT = 'e=${VISUAL:-${EDITOR:-vi}}; b=${e%% *}; case $e in *" --") ;; *) '
  .. "case ${b##*/} in "
  .. table.concat(editor_lib.LINE_EDITORS, "|")
  .. ') exec $e "+$2" "$1";; esac;; esac; exec $e "$1"'

function M.editor_options(run, abs, line)
  local options = { cwd = run.vault.path }
  local editor = run.eff.editor
  if editor and not editor_lib.is_env(editor) then
    options.command = { unpack(editor) }
    if line and editor_lib.takes_line(editor) and editor[#editor] ~= "--" then
      options.command[#options.command + 1] = "+" .. line
    end
    options.command[#options.command + 1] = abs
  else
    options.command = line and { "sh", "-c", DEFAULT_EDITOR_AT, "_", abs, tostring(line) }
      or { "sh", "-c", DEFAULT_EDITOR, "_", abs }
    options.interactive = true
  end
  return options
end

local function new_pane(run, layout, ctx)
  local where = run.opts.open_in
  if where == "split" then
    return rex.session.new_split({
      anchor_id = ctx.block_id,
      direction = "horizontal",
      side = "after",
      focus = true,
      layout = layout,
    })
  elseif where == "tab" then
    return rex.session.new_window({ layout = layout })
  end
  return rex.session.new_layer({ bounds = run.opts.float, focus = true, layout = layout })
end

local MAX_LABEL = 128

-- "<vault>: <note path>", cut from the left to Rex's 128-character label limit.
function M.label(vault_name, rel)
  rel = tostring(vault_name) .. ": " .. rel
  local chars = select(2, rel:gsub("[^\128-\191]", ""))
  if chars <= MAX_LABEL then
    return rel
  end
  local i, kept = #rel + 1, 0
  while kept < MAX_LABEL - 1 do
    i = i - 1
    if not rel:sub(i, i):match("[\128-\191]") then
      kept = kept + 1
    end
  end
  return "…" .. rel:sub(i)
end

-- Opens the note in a new pane labelled with its path; returns the pane's block id.
-- line, if given, is where editors that support it start.
function M.open(run, rel_path, ctx, line)
  local abs = paths.join(run.vault.path, rel_path)
  local layout = rex.layout.block({
    flavor = "com.superlogical.terminal.shell",
    options = M.editor_options(run, abs, line),
  })
  local res, err = new_pane(run, layout, ctx or {})
  if not res then
    error("Could not open " .. paths.basename(abs) .. ": " .. tostring(err), 0)
  end
  local id = type(res.block_ids) == "table" and res.block_ids[1]
  if id then
    rex.session.focus_block({ block_id = id })
    local ok, why =
      rex.session.set_block_label({ block_id = id, label = M.label(run.vault.name, rel_path) })
    if not ok then
      rex.log("warn", "rex-obsidian: could not label the pane: " .. tostring(why))
    end
  end
  return id or nil
end

return M
