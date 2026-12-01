-- luacheck: globals rex
local helper = require("spec.helper")
local config = require("rex-obsidian.lib.config")
local find = require("rex-obsidian.lib.cmd.find")

local p = io.popen("uname -s")
local HOST_OS = p:read("*l")
p:close()

local function opened(f)
  for _, c in ipairs(f.calls) do
    if c.name == "new_layer" then
      return c.args.layout.options.command[5]
    end
  end
end

local function titles(items)
  local out = {}
  for i, item in ipairs(items) do
    out[i] = item.title
  end
  return out
end

describe("find.run", function()
  local home, vault, max_items

  local function opts()
    return config.validate(
      { vaults = { { name = "v", path = vault } }, editor = { "$EDITOR" }, templates = "tpl" },
      function() end
    )
  end

  local function fake(answers, exec)
    return helper.fake_rex({
      env = { HOME = home },
      uname = HOST_OS,
      answers = answers,
      exec = exec,
    })
  end

  before_each(function()
    home = helper.tmpdir()
    vault = home .. "/vault"
    helper.write(vault .. "/a.md", "a")
    helper.write(vault .. "/sub/b.md", "b")
    helper.write(vault .. "/.obsidian/x.md", "x")
    helper.write(vault .. "/tpl/t.md", "t")
    os.execute("touch -t 202601010000 '" .. vault .. "/a.md'")
    os.execute("touch -t 202602010000 '" .. vault .. "/sub/b.md'")
    max_items = find.MAX_ITEMS
  end)
  after_each(function()
    find.MAX_ITEMS = max_items
    helper.restore()
  end)

  it("offers notes newest first without hidden or template notes", function()
    local f = fake({ "1" })
    find.run(opts(), {})
    assert.same({ "b", "a" }, titles(f.prompts[1].items))
    assert.equal("Filter notes", f.prompts[1].placeholder)
    assert.is_true(f.prompts[1].allow_other)
    assert.equal(vault .. "/sub/b.md", opened(f))
  end)

  it("creates and opens a note for typed text", function()
    local f = fake({ { text = "Brand new" } })
    find.run(opts(), {})
    assert.equal("", helper.read(vault .. "/Brand new.md"))
    assert.equal(vault .. "/Brand new.md", opened(f))
  end)

  it("says how many notes are shown when the list is trimmed", function()
    find.MAX_ITEMS = 1
    local f = fake({ { nil, "cancelled" } })
    find.run(opts(), {})
    assert.same({ "b" }, titles(f.prompts[1].items))
    assert.equal("Showing 1 most recent of 2; type a name to open any", f.prompts[1].placeholder)
    assert.is_nil(opened(f))
  end)

  it("opens a typed note that the trimmed list left out", function()
    find.MAX_ITEMS = 1
    local f = fake({ { text = " A " } })
    find.run(opts(), {})
    assert.equal(vault .. "/a.md", opened(f))
    local ls = io.popen("ls '" .. vault .. "'")
    local listing = ls:read("*a")
    ls:close()
    assert.equal("a.md\nsub\ntpl\n", listing)
  end)

  it("fails when find times out", function()
    fake({}, function(argv)
      if argv[1] == "find" then
        return { code = -1, stdout = "", stderr = "", ok = false, timed_out = true }
      end
    end)
    assert.has_error(function()
      find.run(opts(), {})
    end, "find timed out")
  end)

  it("logs skipped regex ignore filters", function()
    helper.write(
      vault .. "/.obsidian/app.json",
      helper.json.encode({ userIgnoreFilters = { "/x/" } })
    )
    local f = fake({ { nil, "cancelled" } })
    find.run(opts(), {})
    assert.same(
      { level = "info", msg = "rex-obsidian: skipping regex ignore filter /x/" },
      f.logs[#f.logs]
    )
  end)

  it("fails from the command line before listing notes", function()
    local f = fake({})
    assert.has_error(function()
      find.run(opts(), { origin = "cli" })
    end, "Find Note needs a Rex app to pick from; run it from the palette.")
    assert.equal(0, #f.execs)
  end)

  it("fails plainly on an unsupported system without listing", function()
    local f = helper.fake_rex({ env = { HOME = home }, uname = "SunOS", answers = {} })
    assert.has_error(function()
      find.run(opts(), {})
    end, "Unsupported system: SunOS")
    assert.equal(0, #f.prompts)
    for _, argv in ipairs(f.execs) do
      assert.not_equal("find", argv[1])
    end
  end)
end)
