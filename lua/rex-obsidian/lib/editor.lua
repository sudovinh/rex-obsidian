-- Editor helpers: the "$EDITOR" marker, GUI detection, and shell lookup.
local fs = require("rex-obsidian.lib.fs")
local paths = require("rex-obsidian.lib.paths")

local M = {}

M.ENV = "$EDITOR"

local MARK = "@@REXED@@"
-- Run through sh so fish and nu don't need to parse the POSIX expansion.
local LOOKUP = "sh -c 'printf \"\\n" .. MARK .. '%s\\n" "${VISUAL:-${EDITOR:-vi}}"\''

local GUI = {}
for _, name in ipairs({ "code", "cursor", "subl", "zed", "mate", "mvim", "open", "bbedit" }) do
  GUI[name] = true
end

-- Editors that take "+LINE" before the file to open it at that line.
M.LINE_EDITORS = { "vi", "vim", "nvim", "nano", "kak", "micro", "emacs" }
local LINE = {}
for _, name in ipairs(M.LINE_EDITORS) do
  LINE[name] = true
end

function M.takes_line(argv)
  return LINE[paths.basename(argv[1])] == true
end

function M.is_env(argv)
  return type(argv) == "table" and #argv == 1 and argv[1] == M.ENV
end

function M.is_gui(argv)
  if type(argv) ~= "table" or not argv[1] then
    return false
  end
  if GUI[paths.basename(argv[1])] then
    return true
  end
  for i = 2, #argv do
    if argv[i] == "--wait" or argv[i] == "-w" then
      return true
    end
  end
  return false
end

-- The editor a login shell would use; nil if it can't be found.
function M.resolve(env)
  local shell = env and env.SHELL
  if not shell or shell == "" then
    shell = "/bin/sh"
  end
  -- Heavy rc files (nvm, conda) can take several seconds; only Set Up waits on this.
  local res = fs.exec({ shell, "-lic", LOOKUP }, 10)
  if not res or res.timed_out then
    return nil
  end
  local out = res.stdout or ""
  local last
  local from = 1
  while true do
    local s, e = out:find(MARK, from, true)
    if not s then
      break
    end
    last = e + 1
    from = e + 1
  end
  if not last then
    return nil
  end
  local value = out:sub(last):match("^[^\n]*"):match("^%s*(.-)%s*$")
  if value == "" then
    return nil
  end
  return value
end

function M.describe(argv, resolved)
  if M.is_env(argv) then
    return M.ENV .. " (" .. (resolved or "unknown") .. ")"
  end
  return table.concat(argv, " ")
end

function M.split(command)
  local argv = {}
  for word in command:gmatch("%S+") do
    argv[#argv + 1] = word
  end
  return argv
end

-- Asks which editor to use. Returns argv ({ ENV } for the shell's), resolved; nil if
-- cancelled. ui requires this module, so it loads here to avoid a cycle.
function M.ask(env, saved, title)
  local ui = require("rex-obsidian.lib.ui")
  title = title or "Obsidian: Set Up: Editor"
  local resolved = M.resolve(env)
  local start = resolved
  if saved and not M.is_env(saved) then
    start = table.concat(saved, " ")
  end
  while true do
    local choice = ui.pick({
      title = title,
      items = {
        { id = "env", title = "Use $EDITOR", detail = "now: " .. (resolved or "unknown") },
        { id = "type", title = "Type a command…" },
      },
    })
    if choice == nil then
      return nil
    end
    local argv, gui
    if choice == "env" then
      argv = { M.ENV }
    else
      local text = ui.input({ title = title, placeholder = "Such as nvim", value = start })
      if text == nil then
        return nil
      end
      argv = M.split(text)
    end
    if #argv > 0 then
      if M.is_env(argv) then
        gui = resolved and M.is_gui(M.split(resolved))
      else
        gui = M.is_gui(argv)
      end
      if not gui then
        return argv, resolved
      end
      local ok = ui.pick({
        title = "Opens outside Rex",
        items = {
          {
            id = "use",
            title = "Use it anyway",
            subtitle = "Notes open in another app; the pane waits until you close the file.",
          },
          { id = "back", title = "Pick another editor" },
        },
      })
      if ok == nil then
        return nil
      end
      if ok == "use" then
        return argv, resolved
      end
    end
  end
end

return M
