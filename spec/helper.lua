-- Shared test setup: module loader for "rex-obsidian.*" and temp-dir helpers.
local helper = {}
package.loaded["spec.helper"] = helper

helper.json = require("dkjson")

-- "rex-obsidian" -> lua/rex-obsidian/init.lua, "rex-obsidian.x.y" -> lua/rex-obsidian/x/y.lua
table.insert(package.loaders, 2, function(name)
  local rest = name:match("^rex%-obsidian%.(.+)$")
  local path
  if name == "rex-obsidian" then
    path = "./lua/rex-obsidian/init.lua"
  elseif rest then
    path = "./lua/rex-obsidian/" .. rest:gsub("%.", "/") .. ".lua"
  else
    return nil
  end
  local chunk, err = loadfile(path)
  return chunk or ("\n\tcannot load " .. path .. ": " .. tostring(err))
end)

local function dirname(path)
  return path:match("^(.*)/[^/]*$")
end

-- Creates a fresh empty directory and returns its path.
function helper.tmpdir()
  local path = os.tmpname()
  os.remove(path)
  assert(os.execute("mkdir -p '" .. path .. "'") == 0)
  return path
end

-- Writes text to path, creating parent directories.
function helper.write(path, text)
  local dir = dirname(path)
  if dir then
    assert(os.execute("mkdir -p '" .. dir .. "'") == 0)
  end
  local f = assert(io.open(path, "wb"))
  f:write(text)
  f:close()
end

function helper.read(path)
  local f = assert(io.open(path, "rb"))
  local text = f:read("*a")
  f:close()
  return text
end

local function shell_quote(s)
  return "'" .. s:gsub("'", "'\\''") .. "'"
end

-- Test-only: lib code must never use io.popen.
local function run(argv)
  local parts = {}
  for i, a in ipairs(argv) do
    parts[i] = shell_quote(a)
  end
  local err_file = os.tmpname()
  local cmd = table.concat(parts, " ") .. " 2>" .. shell_quote(err_file) .. "; echo __rc=$?"
  local p = assert(io.popen(cmd, "r"))
  local out = p:read("*a")
  p:close()
  local stderr = helper.read(err_file)
  os.remove(err_file)
  local body, code = out:match("^(.*)__rc=(%d+)\n$")
  code = tonumber(code)
  return { code = code, stdout = body, stderr = stderr, ok = code == 0, timed_out = false }
end

local function env_lines(env)
  local keys = {}
  for k in pairs(env) do
    keys[#keys + 1] = k
  end
  table.sort(keys)
  local out = {}
  for _, k in ipairs(keys) do
    out[#out + 1] = k .. "=" .. env[k] .. "\n"
  end
  return { code = 0, stdout = table.concat(out), stderr = "", ok = true, timed_out = false }
end

local function canned(text)
  return { code = 0, stdout = text, stderr = "", ok = true, timed_out = false }
end

local function keys(...)
  local set = {}
  for _, k in ipairs({ ... }) do
    set[k] = true
  end
  return set
end

-- Arguments the real session methods accept; others are rejected like Rex does.
local SESSION_ARGS = {
  new_split = keys(
    "session_id",
    "anchor_id",
    "window_id",
    "direction",
    "side",
    "ratio",
    "focus",
    "layout"
  ),
  new_layer = keys("session_id", "window_id", "bounds", "focus", "layout"),
  new_window = keys("session_id", "focus", "layout", "window_label"),
  focus_block = keys("session_id", "block_id"),
  describe_block = keys("session_id", "block_id"),
  set_block_label = keys("session_id", "block_id", "label"),
  view = keys("session_id"),
}

-- Installs a fake `rex` global. opts: env, uname, exec(argv, o), start(argv, o), answers,
-- session, block. rex.exec.start calls are recorded in fake.starts; without opts.start
-- they return a handle.
-- An answer of { nil, reason } makes the prompt return nil, reason. opts.session[name] is a
-- canned result or a function(args) -> result, err; opts.block[method] likewise.
local real_open = io.open
local REX_MODES = {}
for _, m in ipairs({ "r", "rb", "w", "wb", "a", "ab", "r+", "rb+", "w+", "wb+", "a+", "ab+" }) do
  REX_MODES[m] = true
end

function helper.fake_rex(opts)
  opts = opts or {}
  local fake = {
    execs = {},
    starts = {},
    prompts = {},
    calls = {},
    block_calls = {},
    server_calls = {},
    logs = {},
    uname = opts.uname,
  }
  local answer = 0

  local function next_answer(t)
    fake.prompts[#fake.prompts + 1] = t
    answer = answer + 1
    local a = (opts.answers or {})[answer]
    if type(a) == "table" and a[1] == nil and type(a[2]) == "string" then
      return nil, a[2]
    end
    return a
  end

  local function session_call(name)
    return function(args)
      fake.calls[#fake.calls + 1] = { name = name, args = args }
      local allowed = SESSION_ARGS[name]
      for key in pairs(allowed and args or {}) do
        if not allowed[key] then
          return nil, "unknown argument '" .. key .. "'"
        end
      end
      local canned_result = (opts.session or {})[name]
      if type(canned_result) == "function" then
        return canned_result(args)
      end
      return canned_result or { block_ids = { "block:1" } }
    end
  end

  -- Real Rex raises on empty or duplicate item ids.
  local function pick(t)
    local ids = {}
    for i, item in ipairs(t.items or {}) do
      if item.id == nil or item.id == "" then
        error("rex.ui.pick: items[" .. i .. "]: id is required")
      end
      if ids[item.id] then
        error("duplicate item id '" .. tostring(item.id) .. "'")
      end
      ids[item.id] = true
    end
    return next_answer(t)
  end

  local function exec(argv, o)
    fake.execs[#fake.execs + 1] = argv
    if opts.exec then
      local res, err = opts.exec(argv, o)
      if res or err then
        return res, err
      end
    end
    if argv[2] == "-lic" then
      local x = opts.shell_editor
      if x == nil then
        x = "vi"
      end
      if x == false then
        return { code = 1, stdout = "", stderr = "", ok = false, timed_out = false }
      end
      return canned("noise\n@@REXED@@" .. x .. "\n")
    end
    if opts.env and #argv == 1 and argv[1] == "env" then
      return env_lines(opts.env)
    end
    if opts.uname and argv[1] == "uname" and argv[2] == "-s" then
      return canned(opts.uname .. "\n")
    end
    return run(argv)
  end

  -- Like Rex, rex.exec is callable and has start().
  local exec_table = setmetatable({
    start = function(argv, o)
      fake.starts[#fake.starts + 1] = { argv = argv, opts = o }
      if opts.start then
        return opts.start(argv, o)
      end
      -- Still running when waited on, like a GUI opener.
      return {
        pid = 1,
        wait = function()
          return nil, "timeout"
        end,
      }
    end,
  }, {
    __call = function(_, argv, o)
      return exec(argv, o)
    end,
  })

  -- Rex's io.open takes fewer modes than Lua's and returns no errno.
  _G.io.open = function(path, mode)
    mode = mode or "r"
    if not REX_MODES[mode] then
      error("bad argument #2 to 'open' (invalid option: " .. mode .. ")", 2)
    end
    local f, err = real_open(path, mode)
    return f, err
  end

  _G.rex = {
    exec = exec_table,
    json = {
      encode = helper.json.encode,
      decode = function(text)
        local value, _, msg = helper.json.decode(text)
        if value == nil then
          return nil, msg or "invalid JSON"
        end
        return value
      end,
    },
    ui = { input = next_answer, pick = pick },
    layout = {
      block = function(t)
        return { kind = "block", flavor = t.flavor, options = t.options }
      end,
    },
    session = setmetatable({}, {
      __index = function(_, name)
        return session_call(name)
      end,
    }),
    block = {
      call = function(creator, method, args)
        fake.block_calls[#fake.block_calls + 1] =
          { creator = creator, method = method, args = args }
        local canned_result = (opts.block or {})[method]
        if type(canned_result) == "function" then
          return canned_result(args)
        end
        return canned_result
      end,
    },
    log = function(level, msg)
      fake.logs[#fake.logs + 1] = { level = level, msg = msg }
    end,
    call = function(method, args)
      fake.server_calls[#fake.server_calls + 1] = { method = method, args = args }
      if opts.call_error then
        return nil, opts.call_error
      end
      return {}
    end,
  }
  return fake
end

function helper.restore()
  _G.rex = nil
  _G.io.open = real_open
end

return helper
