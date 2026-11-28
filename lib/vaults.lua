-- Locates and parses Obsidian's obsidian.json vault list. Pure: no io.
local M = {}

local FILE = "obsidian/obsidian.json"

function M.locations(env, os_name)
  local home = env.HOME
  local xdg = (env.XDG_CONFIG_HOME and env.XDG_CONFIG_HOME ~= "") and env.XDG_CONFIG_HOME
    or (home .. "/.config")
  local list = {}
  if os_name == "Darwin" then
    list[#list + 1] = home .. "/Library/Application Support/" .. FILE
  end
  list[#list + 1] = xdg .. "/" .. FILE
  if os_name ~= "Darwin" then
    list[#list + 1] = home .. "/.var/app/md.obsidian.Obsidian/config/" .. FILE
    list[#list + 1] = home .. "/snap/obsidian/current/.config/" .. FILE
  end
  return list
end

local function strip(path)
  return (path:gsub("/+$", ""))
end

function M.parse(tbl)
  local list = {}
  for id, v in pairs(type(tbl) == "table" and tbl.vaults or {}) do
    if type(v) == "table" and type(v.path) == "string" and v.path ~= "" then
      local path = strip(v.path)
      list[#list + 1] = { id = id, name = path:match("[^/]*$"), path = path }
    end
  end
  table.sort(list, function(a, b)
    if a.name ~= b.name then
      return a.name < b.name
    end
    return a.id < b.id
  end)
  return list
end

function M.id_for(list, path)
  path = strip(path)
  for _, v in ipairs(list) do
    if v.path == path then
      return v.id
    end
  end
  return nil
end

return M
