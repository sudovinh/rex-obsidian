-- Save Pane Output: the last lines of a terminal pane, saved as a new note.
local dates = require("rex-obsidian.lib.dates")
local location = require("rex-obsidian.lib.location")
local note = require("rex-obsidian.lib.cmd.note")
local notes = require("rex-obsidian.lib.notes")
local runtime = require("rex-obsidian.lib.runtime")
local ui = require("rex-obsidian.lib.ui")

local M = {}

local TITLE = "Obsidian: Save Pane Output"
local TERMINAL = "com.superlogical.terminal"
local MAX_BYTES = 900000
local NO_TERMINAL = "No terminal pane to save output from."

local function call(method, args)
  return rex.block.call(TERMINAL, method, args)
end

local function is_terminal(id)
  if not id then
    return false
  end
  local info = rex.session.describe_block({ block_id = id })
  return type(info) == "table"
    and type(info.block) == "table"
    and info.block.creator_name == TERMINAL
end

-- ctx.block_id if it is a terminal, else the focused block of the active window.
local function target_block(ctx)
  if is_terminal(ctx.block_id) then
    return ctx.block_id
  end
  local view = rex.session.view({})
  for _, w in ipairs(type(view) == "table" and view.windows or {}) do
    if w.window_id == view.active_window_id then
      if is_terminal(w.focused_block_id) then
        return w.focused_block_id
      end
      break
    end
  end
  error(NO_TERMINAL, 0)
end

-- Start of the last n lines and end of the text before trailing whitespace.
local function tail_bounds(text, n)
  local stop = #text
  while stop > 0 and text:sub(stop, stop):match("%s") do
    stop = stop - 1
  end
  local i, seen = stop, 0
  while i > 0 do
    if text:byte(i) == 10 then
      seen = seen + 1
      if seen == n then
        break
      end
    end
    i = i - 1
  end
  return i + 1, stop
end

-- Last n lines of the pane; long output arrives in parts and only the tail is kept.
local function read_tail(id, n)
  local res, err = call(
    "format",
    { block_id = id, format = "text", trim = true, unwrap = true, max_bytes = MAX_BYTES }
  )
  if not res then
    error("Could not read the pane: " .. tostring(err), 0)
  end
  local text = res.content or ""
  local offset, more = #text, res.id ~= nil and res.eof ~= true
  while more do
    local part
    part, err =
      call("blob_read", { block_id = id, id = res.id, offset = offset, max_bytes = MAX_BYTES })
    if not part then
      error("Could not read the pane: " .. tostring(err), 0)
    end
    local data = part.data or ""
    offset = offset + #data
    text = text:sub((tail_bounds(text, n))) .. data
    more = part.eof ~= true and data ~= ""
  end
  local first, last = tail_bounds(text, n)
  return text:sub(first, last)
end

local function decode(s)
  return (s:gsub("%%(%x%x)", function(hex)
    return string.char(tonumber(hex, 16))
  end))
end

-- pwd is a path or a file:// URL with an optional host.
local function from_pwd(pwd)
  if type(pwd) ~= "string" then
    return nil
  end
  local rest = pwd:match("^file://(.*)$")
  if rest then
    pwd = decode(rest:match("^[^/]*(/.*)$") or "")
  end
  return pwd ~= "" and pwd or nil
end

-- The directory the shell reported, else the foreground process's, else nil.
local function pane_dir(id)
  local dir = from_pwd((call("pwd", { block_id = id }) or {}).pwd)
  if dir then
    return dir
  end
  local proc = call("process", { block_id = id }) or {}
  for _, p in ipairs({ proc.foreground, proc.child }) do
    if type(p) == "table" and type(p.cwd) == "string" and p.cwd ~= "" then
      return p.cwd
    end
  end
end

local function ask_title(run, ctx, args)
  if args.title then
    return args.title
  end
  if ui.headless(ctx) then
    error("Pass title=... to save pane output from the command line.", 0)
  end
  return ui.input({
    title = TITLE,
    placeholder = "Note title",
    value = "Output " .. dates.format("YYYY-MM-DD HHmm", run.now),
  })
end

function M.run(opts, ctx, args)
  args = args or {}
  local run = runtime.ensure(opts, ctx, nil)
  if not run then
    return
  end
  local id = target_block(ctx)
  local text = read_tail(id, run.opts.save_output.lines)
  if not text:match("%S") then
    error("The pane has no output to save.", 0)
  end
  local dir = pane_dir(id)
  local folder = location.folder(
    run,
    ctx,
    args,
    run.opts.save_output.folder or run.settings.new_file.folder,
    TITLE .. ": Folder"
  )
  if folder == nil then
    return
  end
  local title = ask_title(run, ctx, args)
  if title == nil then
    return
  end
  local body = notes.fence(text) .. "\n"
  if dir then
    body = "Directory: " .. dir .. "\n\n" .. body
  end
  note.create_titled(run, title, nil, folder, body)
end

return M
