-- Pure path and title helpers. "/" is the only separator.
local M = {}

function M.normalize(p)
  local abs = p:sub(1, 1) == "/"
  local parts = {}
  for seg in p:gmatch("[^/]+") do
    if seg == ".." then
      if #parts > 0 and parts[#parts] ~= ".." then
        table.remove(parts)
      elseif not abs then
        parts[#parts + 1] = seg
      end
    elseif seg ~= "." then
      parts[#parts + 1] = seg
    end
  end
  local out = table.concat(parts, "/")
  if abs then
    return "/" .. out
  end
  return out
end

function M.join(...)
  local parts = {}
  for _, p in ipairs({ ... }) do
    if p ~= "" then
      parts[#parts + 1] = p
    end
  end
  return M.normalize(table.concat(parts, "/"))
end

function M.expand(p, home)
  if p == "~" then
    return home
  end
  if p:sub(1, 2) == "~/" then
    return home .. p:sub(2)
  end
  return p
end

-- The inverse of expand: a path under home as ~/..., anything else unchanged.
function M.collapse(p, home)
  home = home and home:gsub("/+$", "")
  if home == nil or home == "" then
    return p
  end
  if p == home then
    return "~"
  end
  if p:sub(1, #home + 1) == home .. "/" then
    return "~" .. p:sub(#home + 1)
  end
  return p
end

function M.within(root, p)
  root, p = M.normalize(root), M.normalize(p)
  if root == "/" then
    return p:sub(1, 1) == "/"
  end
  return p == root or p:sub(1, #root + 1) == root .. "/"
end

function M.resolve(vault, rel)
  if rel:sub(1, 1) == "/" then
    return nil, "Path must be relative to the vault."
  end
  local abs = M.join(vault, rel)
  if not M.within(vault, abs) then
    return nil, "Path is outside the vault."
  end
  return abs
end

function M.dirname(p)
  return p:match("^(.*)/[^/]*$") or "."
end

function M.basename(p)
  return p:match("[^/]*$")
end

function M.stem(p)
  local base = M.basename(p)
  return (base:gsub("%.md$", ""))
end

-- For typed titles only; never run vault-relative paths through this.
function M.clean_title(s)
  s = s:gsub('[\\/:*?"<>|#^%[%]]', "")
  s = s:gsub("%s", " "):gsub("%c", "")
  s = s:gsub(" +", " ")
  s = s:gsub("^[%s.]+", ""):gsub("[%s.]+$", "")
  if s == "" then
    return "Untitled"
  end
  return s
end

function M.available(abs, exists)
  if not exists(abs) then
    return abs
  end
  local base, ext = abs:match("^(.*)(%.[^./]*)$")
  if not base then
    base, ext = abs, ""
  end
  local n = 1
  while exists(base .. " " .. n .. ext) do
    n = n + 1
  end
  return base .. " " .. n .. ext
end

local NOTE_EXTS = { md = true, canvas = true, base = true }

function M.with_md(p)
  local ext = M.basename(p):match("%.(%w+)$")
  if ext and NOTE_EXTS[ext:lower()] then
    return p
  end
  return p .. ".md"
end

-- Whether p names a Markdown note once with_md has added any missing extension.
function M.is_markdown(p)
  return M.with_md(p):lower():sub(-3) == ".md"
end

return M
