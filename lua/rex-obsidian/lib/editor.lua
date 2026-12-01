-- Editor helpers: the "$EDITOR" marker, GUI detection, and shell lookup.
local fs = require("rex-obsidian.lib.fs")
local paths = require("rex-obsidian.lib.paths")

local M = {}

M.ENV = "$EDITOR"

local MARK = "@@REXED@@"
local LOOKUP = 'printf "\\n' .. MARK .. '%s\\n" "${VISUAL:-${EDITOR:-vi}}"'

local GUI = {}
for _, name in ipairs({ "code", "cursor", "subl", "zed", "mate", "mvim", "open", "bbedit" }) do
  GUI[name] = true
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
  local res = fs.exec({ shell, "-lic", LOOKUP }, 5)
  if not res or not res.ok then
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

return M
