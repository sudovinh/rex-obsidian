-- "Choose where to save": pick a vault folder or note, or skip the question.
local findlist = require("rex-obsidian.lib.findlist")
local fs = require("rex-obsidian.lib.fs")
local paths = require("rex-obsidian.lib.paths")
local ui = require("rex-obsidian.lib.ui")

local M = {}

M.INSIDE = "Type a path inside the vault, such as notes/ideas."

M.MAX_BYTES = 60 * 1024

-- find.lua is loaded on use: the commands that call this module are loaded by it.
local function find()
  return require("rex-obsidian.lib.cmd.find")
end

local function trim(s)
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- Typed text to a clean vault-relative path ("" is the root), or raises INSIDE.
local function clean(run, text)
  text = trim(text):gsub("/+$", "")
  -- The list shows the root as "/", so "/x" means x; a full path inside the vault works too.
  local vault = paths.normalize(run.vault.path)
  if text:sub(1, #vault + 1) == vault .. "/" then
    text = text:sub(#vault + 2)
  end
  text = text:gsub("^/+", "")
  if text == "" then
    return ""
  end
  local abs = paths.resolve(run.vault.path, text)
  if not abs then
    error(M.INSIDE, 0)
  end
  return paths.normalize(text)
end

local function skip(run, ctx)
  return ui.headless(ctx) or run.opts.choose_location == false
end

local function list_folders(run)
  local prune = findlist.prune_list(run.settings)
  local argv = findlist.folders_argv(run.vault.path, prune)
  local res, err = fs.exec(argv, find().TIMEOUT)
  if not res then
    return nil, err
  end
  if res.code ~= 0 then
    rex.log(
      "warn",
      "rex-obsidian: find exited " .. tostring(res.code) .. ": " .. tostring(res.stderr)
    )
  end
  return findlist.parse_folders(res.stdout, run.vault.path)
end

-- Whether a folder is one the list hides: under a dot folder or a pruned path.
local function hidden(rel, prune)
  for part in rel:gmatch("[^/]+") do
    if part:sub(1, 1) == "." then
      return true
    end
  end
  for _, p in ipairs(prune) do
    if type(p) == "table" then
      if rel:sub(1, #p.prefix) == p.prefix then
        return true
      end
    elseif rel == p or rel:sub(1, #p + 1) == p .. "/" then
      return true
    end
  end
  return false
end

local function as_id(rel)
  return rel == "" and "/" or rel
end

local function folder_item(id, detail)
  return {
    id = id,
    title = id == "/" and "/ (vault root)" or id,
    icon = "folder",
    detail = detail,
  }
end

-- default is a vault-relative folder ("" is the root); last, if set, is listed first.
-- Returns the folder (nil if cancelled) and whether it was chosen in the list.
function M.folder(run, ctx, args, default, title, last)
  default = trim(default or ""):gsub("^/+", ""):gsub("/+$", "")
  local given = args and args.folder
  if given ~= nil then
    return clean(run, tostring(given))
  end
  if skip(run, ctx) then
    return default
  end
  local folders, err = list_folders(run)
  if not folders then
    rex.log("warn", "rex-obsidian: could not list folders: " .. tostring(err))
    return default
  end
  -- Lead items: last used (if it still exists), the default, then the root.
  local leads, details = {}, {}
  local function lead(id, detail)
    if not details[id] then
      leads[#leads + 1] = id
      details[id] = detail or false
    end
  end
  if
    last
    and last ~= default
    and fs.is_dir(paths.join(run.vault.path, last))
    and not hidden(last, (findlist.prune_list(run.settings)))
  then
    lead(as_id(last), "last used")
  end
  lead(as_id(default), "default")
  lead("/")
  if #folders == 0 and #leads == 1 then
    return default
  end
  local items, bytes = {}, 0
  for _, id in ipairs(leads) do
    items[#items + 1] = folder_item(id, details[id] or nil)
    bytes = bytes + #rex.json.encode(items[#items]) + 1
  end
  local total = #items
  for _, rel in ipairs(folders) do
    if details[rel] == nil then
      total = total + 1
      local item = folder_item(rel)
      bytes = bytes + #rex.json.encode(item) + 1
      if #items < find().MAX_ITEMS and bytes <= M.MAX_BYTES and #items == total - 1 then
        items[#items + 1] = item
      end
    end
  end
  local placeholder = "Filter folders, or type a new one"
  if #items < total then
    placeholder = "Showing " .. #items .. " of " .. total .. "; type a path for any"
  end
  local answer = ui.pick({
    title = title or "Obsidian: Folder",
    placeholder = placeholder,
    items = items,
    allow_other = true,
  })
  if answer == nil then
    return nil
  end
  if type(answer) == "table" then
    local text = trim(answer.text or "")
    if text == "" then
      return nil
    end
    if text == "/" then
      return "", true
    end
    return clean(run, text), true
  end
  if answer == "/" then
    return "", true
  end
  return answer, true
end

-- Note target for typed text: an existing note by name, else a new .md path.
local function typed_note(run, text, entries)
  text = trim(text)
  if text == "" then
    return nil
  end
  local rel = clean(run, text)
  if rel == "" then
    error(M.INSIDE, 0)
  end
  if entries then
    local found = findlist.match(entries, rel)
    if found then
      return found
    end
  end
  return paths.with_md(rel)
end

-- default is "daily" or a note path. Returns "daily", a vault-relative note path, or nil.
function M.note(run, ctx, args, default, title)
  default = default or "daily"
  local given = args and args.note
  if given ~= nil then
    if given == "daily" then
      return "daily"
    end
    local target = typed_note(run, tostring(given))
    if not target then
      error(M.INSIDE, 0)
    end
    return target
  end
  if skip(run, ctx) then
    return default
  end
  local entries, err = find().list_notes(run)
  if not entries then
    rex.log("warn", "rex-obsidian: could not list notes: " .. tostring(err))
    return default
  end
  local default_rel = default ~= "daily" and paths.with_md(default) or nil
  local rest = {}
  for _, e in ipairs(entries) do
    if e.rel ~= default_rel then
      rest[#rest + 1] = e
    end
  end
  if #rest == 0 and default == "daily" then
    return default
  end
  local lead = {}
  local pick_rels = {}
  if default == "daily" then
    lead[1] = { id = "daily", title = "Today's daily note", icon = "calendar", detail = "default" }
  else
    local one =
      findlist.items({ { rel = default_rel, mtime = 0 } }, 1, M.MAX_BYTES, rex.json.encode)
    one[1].id = "default"
    one[1].detail = "default"
    lead[1] = one[1]
    pick_rels.default = default_rel
    lead[2] = { id = "daily", title = "Today's daily note", icon = "calendar" }
  end
  -- The lead items count toward the same caps as the notes after them.
  local lead_bytes = 0
  for _, item in ipairs(lead) do
    lead_bytes = lead_bytes + #rex.json.encode(item) + 1
  end
  local items, shown, total, rels =
    findlist.items(rest, find().MAX_ITEMS - #lead, M.MAX_BYTES - lead_bytes, rex.json.encode)
  for _, item in ipairs(items) do
    lead[#lead + 1] = item
    pick_rels[item.id] = rels[tonumber(item.id)]
  end
  local placeholder = "Filter notes, or type a new one"
  if shown < total then
    local fixed = #lead - shown
    placeholder = "Showing " .. #lead .. " of " .. (fixed + total) .. "; type a name for any"
  end
  local answer = ui.pick({
    title = title or "Obsidian: Note",
    placeholder = placeholder,
    items = lead,
    allow_other = true,
  })
  if answer == nil then
    return nil
  end
  if type(answer) == "table" then
    return typed_note(run, answer.text or "", entries)
  end
  if answer == "daily" then
    return "daily"
  end
  return pick_rels[answer] or error("Note not found: " .. tostring(answer), 0)
end

return M
