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

-- Lists every folder under the vault, pruning the same ones as argv.
function M.folders_argv(vault, prune)
  vault = strip_slashes(vault)
  local argv = { "find", "-H", vault, "-mindepth", "1" }
  append(argv, unpack(prune_group(vault, prune)))
  append(argv, "-prune", "-o", "-type", "d", "-print")
  return argv
end

-- Runs grep with the given options and pattern over every note.
local function grep_notes(vault, prune, ...)
  vault = strip_slashes(vault)
  local argv = { "find", "-H", vault, "-mindepth", "1" }
  append(argv, unpack(prune_group(vault, prune)))
  append(argv, "-prune", "-o", "-name", "*.md", "-type", "f")
  append(argv, "-exec", "grep", "-H", "-n", "--null", ...)
  append(argv, "{}", "+")
  return argv
end

-- Finds the first line containing text (literal, any case) in each note.
function M.grep_argv(vault, prune, text)
  return grep_notes(vault, prune, "-i", "-F", "-m", "1", "-e", text)
end

-- Finds every open task ("- [ ] ...", any bullet or number) in each note.
function M.tasks_argv(vault, prune)
  -- [ \t], not [[:space:]]: in a UTF-8 locale that also matches NBSP, which Lua won't.
  local pattern = "^[ \t]*([-*+]|[0-9]+[.)])[ \t]+\\[ \\]([ \t\r]|$)"
  return grep_notes(vault, prune, "-E", "-e", pattern)
end

-- Lines are "<path>\0<line>:<text>". Returns { rel, line, text } for each.
function M.parse_grep(stdout, vault)
  local prefix = strip_slashes(vault) .. "/"
  local out = {}
  for record in (stdout or ""):gmatch("[^\n]+") do
    local path, line, text = record:match("^([^%z]+)%z(%d+):(.*)$")
    if path then
      if path:sub(1, #prefix) == prefix then
        path = path:sub(#prefix + 1)
      end
      out[#out + 1] = { rel = path, line = tonumber(line), text = (text:gsub("\r$", "")) }
    end
  end
  return out
end

-- Vault-relative folder paths, sorted.
function M.parse_folders(stdout, vault)
  local prefix = strip_slashes(vault) .. "/"
  local out = {}
  for line in (stdout or ""):gmatch("[^\r\n]+") do
    if line:sub(1, #prefix) == prefix then
      line = line:sub(#prefix + 1)
    end
    if line ~= "" then
      out[#out + 1] = line
    end
  end
  table.sort(out)
  return out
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

-- Ids are positions in the list, which keeps the payload small; see M.items.
local function to_item(entry, id)
  local folder, name = entry.rel:match("^(.*)/([^/]*)$")
  name = name or entry.rel
  return {
    id = id,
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
-- Returns the items, how many there are, the total, and the note path for each item id.
function M.items(entries, max_items, max_bytes, encode)
  local sorted = {}
  for i, e in ipairs(entries) do
    sorted[i] = e
  end
  table.sort(sorted, newest_first)
  local items, rels, bytes = {}, {}, 0
  for _, entry in ipairs(sorted) do
    local item = to_item(entry, tostring(#items + 1))
    bytes = bytes + #encode(item) + 1
    if #items >= max_items or bytes > max_bytes then
      break
    end
    items[#items + 1] = item
    rels[#items] = entry.rel
  end
  return items, #items, #sorted, rels
end

-- The note typed text names: its name, or its vault path with or without .md, in any
-- case. The newest wins when several match. Nil if none does.
function M.match(entries, text)
  local want = text:lower()
  local best
  for _, entry in ipairs(entries) do
    local rel = entry.rel:lower()
    local bare = rel:gsub("%.md$", "")
    local name = bare:match("[^/]*$")
    if want == rel or want == bare or want == name or want == name .. ".md" then
      if not best or newest_first(entry, best) then
        best = entry
      end
    end
  end
  return best and best.rel
end

return M
