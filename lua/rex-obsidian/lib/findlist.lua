-- Builds the argv that lists a vault's notes and parses its output. Pure: never runs anything.
local M = {}

-- find -path treats these as glob characters.
local function escape_glob(s)
  return (s:gsub("[%*%?%[\\]", "\\%0"))
end

local function strip_slashes(path)
  return (path:gsub("/+$", ""))
end

-- A prune entry is a folder (string, matched exactly) or { prefix = p } (matches p*).
local function prune_pattern(vault, entry)
  local base = escape_glob(vault) .. "/"
  if type(entry) == "table" then
    return base .. escape_glob(entry.prefix) .. "*"
  end
  return base .. escape_glob(entry)
end

local function prune_group(vault, prune)
  local group = { "(", "-name", ".*" }
  for _, entry in ipairs(prune) do
    group[#group + 1] = "-o"
    group[#group + 1] = "-path"
    group[#group + 1] = prune_pattern(vault, entry)
  end
  group[#group + 1] = ")"
  return group
end

local function append(list, ...)
  for _, v in ipairs({ ... }) do
    list[#list + 1] = v
  end
end

local BSD = { Darwin = true, FreeBSD = true }

-- GNU find prints the listing itself; BSD find hands paths to stat.
function M.argv(vault, prune, os_name)
  if os_name ~= "Linux" and not BSD[os_name or ""] then
    return nil, "Unsupported system: " .. tostring(os_name)
  end
  vault = strip_slashes(vault)
  -- -H follows a symlinked vault root only.
  local argv = { "find", "-H", vault, "-mindepth", "1" }
  append(argv, unpack(prune_group(vault, prune)))
  append(argv, "-prune", "-o", "-name", "*.md")
  if os_name == "Linux" then
    append(argv, "-printf", "%T@\t%P\n")
  else
    append(argv, "-exec", "stat", "-f", "%m\t%N", "{}", "+")
  end
  return argv
end

-- Lines are "<mtime>\t<path>". GNU paths are vault-relative, BSD paths are absolute.
function M.parse(stdout, vault)
  local prefix = strip_slashes(vault) .. "/"
  local entries = {}
  for line in (stdout or ""):gmatch("[^\r\n]+") do
    local stamp, path = line:match("^([^\t]*)\t(.+)$")
    local mtime = tonumber(stamp)
    if mtime and path then
      if path:sub(1, #prefix) == prefix then
        path = path:sub(#prefix + 1)
      end
      entries[#entries + 1] = { rel = path, mtime = math.floor(mtime) }
    end
  end
  return entries
end

local function is_regex(filter)
  return #filter > 2 and filter:match("^/.*/$") ~= nil
end

-- Templates folder (exact) plus ignore filters: "dir/" prunes that folder, other entries
-- prune by path prefix. Returns the prunes and the skipped /regex/ filters.
function M.prune_list(settings)
  local list, skipped = {}, {}
  if type(settings.templates_folder) == "string" then
    local folder = strip_slashes(settings.templates_folder)
    if folder ~= "" then
      list[#list + 1] = folder
    end
  end
  for _, filter in ipairs(settings.ignore or {}) do
    if type(filter) == "string" then
      if is_regex(filter) then
        skipped[#skipped + 1] = filter
      else
        local path = filter:gsub("^/+", "")
        local exact = path:match("/$") ~= nil
        path = strip_slashes(path)
        if path ~= "" then
          list[#list + 1] = exact and path or { prefix = path }
        end
      end
    end
  end
  return list, skipped
end

local function to_item(entry)
  local folder, name = entry.rel:match("^(.*)/([^/]*)$")
  name = name or entry.rel
  return {
    id = entry.rel,
    title = (name:gsub("%.md$", "")),
    subtitle = folder,
    icon = "document",
  }
end

local function newest_first(a, b)
  if a.mtime ~= b.mtime then
    return a.mtime > b.mtime
  end
  return a.rel < b.rel
end

-- encode(item) -> string measures each item as it will be sent; +1 is the separator.
function M.items(entries, max_items, max_bytes, encode)
  local sorted = {}
  for i, e in ipairs(entries) do
    sorted[i] = e
  end
  table.sort(sorted, newest_first)
  local items, bytes = {}, 0
  for _, entry in ipairs(sorted) do
    local item = to_item(entry)
    bytes = bytes + #encode(item) + 1
    if #items >= max_items or bytes > max_bytes then
      break
    end
    items[#items + 1] = item
  end
  return items, #items, #sorted
end

return M
