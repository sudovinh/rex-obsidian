-- File operations on top of io, os and rex.exec. Never spawns a shell directly.
local paths = require("rex-obsidian.lib.paths")
local notes = require("rex-obsidian.lib.notes")

local M = {}

local seeded = false

local function random_name()
  return string.format(
    ".rex-obsidian-%d-%d-%06x.tmp",
    os.time(),
    math.floor(os.clock() * 1e6),
    math.random(0, 0xffffff)
  )
end

-- Opens a fresh temp file in dir; tries a few names so none is reused.
local function open_temp(dir)
  -- Seeded here rather than at load so loading this module leaves math.random alone.
  if not seeded then
    math.randomseed(os.time() + math.floor(os.clock() * 1e6))
    seeded = true
  end
  local err
  for _ = 1, 5 do
    local tmp = dir .. "/" .. random_name()
    if not M.exists(tmp) then
      local f, open_err = io.open(tmp, "wb")
      if f then
        return f, tmp
      end
      err = open_err
    end
  end
  return nil, err or "no free temp name"
end

function M.exec(argv, timeout)
  local res, err = rex.exec(argv, { timeout = timeout })
  if not res then
    return nil, err or (argv[1] .. " failed to run")
  end
  if res.timed_out then
    return nil, argv[1] .. " timed out"
  end
  return res
end

function M.read(path)
  local f = io.open(path, "rb")
  if not f then
    return nil
  end
  local text = f:read("*a")
  f:close()
  return text
end

function M.exists(path)
  local f = io.open(path, "rb")
  if f then
    f:close()
    return true
  end
  return false
end

function M.is_dir(path)
  local res = M.exec({ "test", "-d", path }, 5)
  return res ~= nil and res.code == 0
end

function M.read_json(path)
  local text = M.read(path)
  if not text then
    return nil
  end
  local value, err = rex.json.decode(text)
  if type(value) ~= "table" then
    rex.log("warn", "rex-obsidian: could not parse JSON in " .. path .. ": " .. tostring(err))
    return nil
  end
  return value
end

function M.mkdir_p(dir)
  local res, err = M.exec({ "mkdir", "-p", dir }, 5)
  if not res then
    return nil, err
  end
  if res.code ~= 0 then
    return nil, "could not create folder " .. dir
  end
  return true
end

function M.icloud_placeholder(path)
  return M.exists(paths.dirname(path) .. "/." .. paths.basename(path) .. ".icloud")
end

function M.append(path, entry)
  local ok, err = M.mkdir_p(paths.dirname(path))
  if not ok then
    return nil, err
  end
  local suffix = notes.append_suffix(M.read(path) or "", entry)
  local f, open_err = io.open(path, "ab")
  if not f then
    return nil, "could not open " .. paths.basename(path) .. ": " .. tostring(open_err)
  end
  local written, write_err = f:write(suffix)
  local closed, close_err = f:close()
  if not written or not closed then
    return nil,
      "could not write " .. paths.basename(path) .. ": " .. tostring(write_err or close_err)
  end
  return true
end

-- Resolves every link in an absolute path, one readlink per component, like realpath.
-- Only for systems without realpath (macOS before 13).
local function resolve_links(path)
  local rest = {}
  for seg in path:gmatch("[^/]+") do
    rest[#rest + 1] = seg
  end
  local done, i, hops = "", 1, 0
  while i <= #rest do
    local seg = rest[i]
    i = i + 1
    if seg == ".." then
      done = done:match("^(.*)/[^/]*$") or ""
    elseif seg ~= "." then
      local cur = done .. "/" .. seg
      local res = M.exec({ "readlink", cur }, 5)
      local target = res and res.code == 0 and res.stdout:gsub("\n$", "")
      if target and target ~= "" then
        hops = hops + 1
        if hops > 40 then
          return path
        end
        -- Splice the link's target in front of what is left to resolve.
        local parts = {}
        for t in target:gmatch("[^/]+") do
          parts[#parts + 1] = t
        end
        for j = i, #rest do
          parts[#parts + 1] = rest[j]
        end
        rest, i = parts, 1
        if target:sub(1, 1) == "/" then
          done = ""
        end
      else
        done = cur
      end
    end
  end
  return done == "" and "/" or done
end

-- Follows a symlinked target so the link survives the rename.
local function real_path(path)
  local res = M.exec({ "realpath", path }, 5)
  local real = res and res.code == 0 and res.stdout:gsub("\n$", "")
  if real and real ~= "" then
    return real
  end
  if path:sub(1, 1) == "/" then
    return resolve_links(path)
  end
  return path
end

-- The part of an io.open error after the path.
local function reason(err)
  return (tostring(err):gsub("^.*: ", ""))
end

-- Writes through a temp file renamed over the target. The temp starts as a copy of the
-- target so the note keeps its permissions.
function M.replace(path, content)
  path = real_path(path)
  local name = paths.basename(path)
  -- Rex's io.open returns no errno, so a missing file is told apart by its message.
  local target, open_err = io.open(path, "rb+")
  if target then
    target:close()
  elseif not tostring(open_err):lower():find("no such file", 1, true) then
    return nil, name .. " can't be written: " .. reason(open_err)
  end
  local f, tmp = open_temp(paths.dirname(path))
  if not f then
    return nil, "could not write " .. name .. ": " .. tostring(tmp)
  end
  if target then
    f:close()
    local res, err = M.exec({ "cp", "-p", path, tmp }, 5)
    if res and res.code ~= 0 then
      err = "cp exited " .. tostring(res.code) .. ": " .. tostring(res.stderr)
    end
    f = not err and io.open(tmp, "wb")
    if not f then
      os.remove(tmp)
      return nil, "could not write " .. name .. ": " .. tostring(err or "temp file vanished")
    end
  end
  local written, err = f:write(content)
  local closed, close_err = f:close()
  if not written or not closed then
    os.remove(tmp)
    return nil, "could not write " .. name .. ": " .. tostring(err or close_err)
  end
  local renamed, rename_err = os.rename(tmp, path)
  if not renamed then
    os.remove(tmp)
    return nil, "could not replace " .. name .. ": " .. tostring(rename_err)
  end
  return true
end

function M.create(path, content)
  local ok, err = M.mkdir_p(paths.dirname(path))
  if not ok then
    return nil, err
  end
  -- Append mode never truncates, so a note that appears meanwhile is left alone.
  local f, open_err = io.open(path, "ab")
  if not f then
    return nil, "could not create " .. paths.basename(path) .. ": " .. tostring(open_err)
  end
  if f:seek("end") > 0 then
    f:close()
    return nil, paths.basename(path) .. " already exists"
  end
  local written, write_err = f:write(content)
  local closed, close_err = f:close()
  if not written or not closed then
    -- It was empty when opened, so nothing of the user's is lost.
    os.remove(path)
    return nil,
      "could not write " .. paths.basename(path) .. ": " .. tostring(write_err or close_err)
  end
  return true
end

return M
