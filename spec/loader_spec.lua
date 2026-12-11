-- Loads the plugin in a fresh Lua process, the way Rex and plugin managers do,
-- so the test module loader in spec/helper.lua can't hide a broken path.
local helper = require("spec.helper")

-- The checkout this spec file lives in, wherever busted runs from.
local function root()
  local source = debug.getinfo(1, "S").source:gsub("^@", "")
  local dir = source:match("^(.*)/spec/[^/]*$") or "."
  if dir:sub(1, 1) ~= "/" then
    local p = assert(io.popen("pwd"))
    dir = p:read("*l") .. (dir == "." and "" or "/" .. dir:gsub("^%./", ""))
    p:close()
  end
  return dir
end

local ROOT = root()

local NAMES = table.concat({
  "obsidian_capture",
  "obsidian_task",
  "obsidian_new",
  "obsidian_today",
  "obsidian_daily_prev",
  "obsidian_daily_next",
  "obsidian_find",
  "obsidian_search",
  "obsidian_tasks",
  "obsidian_task_done",
  "obsidian_save_output",
  "obsidian_quickadd",
  "obsidian_switch",
  "obsidian_remove_vault",
  "obsidian_editor",
  "obsidian_setup",
}, ",")

local function sh_quote(s)
  return "'" .. s:gsub("'", "'\\''") .. "'"
end

-- Runs Lua code with a stub rex global; returns the registered action names, comma
-- separated, and the exit status.
local function run_lua(config_dir, code)
  local prelude = [[
local names = {}
rex = setmetatable({
  action = function(t) names[#names + 1] = t.name end,
}, { __index = function() return function() end end })
]]
  local script = prelude .. code .. "\nio.write(table.concat(names, ','))\n"
  local cmd = "REX_CONFIG="
    .. sh_quote(config_dir .. "/init.lua")
    .. " lua -e "
    .. sh_quote(script)
    .. " 2>&1"
  local p = assert(io.popen(cmd))
  local out = p:read("*a")
  local ok = p:close()
  return out, ok
end

describe("loading", function()
  it("works from a clone in any folder through the root init.lua", function()
    local config = helper.tmpdir()
    assert(os.execute("mkdir -p " .. sh_quote(config .. "/plugins")) == 0)
    assert(os.execute("ln -s " .. sh_quote(ROOT) .. " " .. sh_quote(config .. "/plugins/obs")) == 0)
    local out = run_lua(
      config,
      ("package.path = %q\nrequire('plugins.obs').setup({})"):format(
        config .. "/?.lua;" .. config .. "/?/init.lua"
      )
    )
    assert.equal(NAMES, out)
  end)

  it("finds its folder when the chunk source is a bare path, as in Rex", function()
    local config = helper.tmpdir()
    assert(os.execute("ln -s " .. sh_quote(ROOT) .. " " .. sh_quote(config .. "/obs")) == 0)
    local path = config .. "/obs/init.lua"
    local out = run_lua(
      config,
      ("local f = io.open(%q)\nlocal src = f:read('*a')\nf:close()\n"):format(path)
        .. ("assert(loadstring(src, %q))().setup({})"):format(path)
    )
    assert.equal(NAMES, out)
  end)

  it("works from lua/ the way Amber loads it", function()
    local config = helper.tmpdir()
    local out = run_lua(
      config,
      ("package.path = %q\nrequire('rex-obsidian').setup({})"):format(
        ROOT .. "/lua/?.lua;" .. ROOT .. "/lua/?/init.lua"
      )
    )
    assert.equal(NAMES, out)
  end)
end)
