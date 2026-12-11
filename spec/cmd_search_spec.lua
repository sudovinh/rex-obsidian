-- luacheck: globals rex
local helper = require("spec.helper")
local config = require("rex-obsidian.lib.config")
local search = require("rex-obsidian.lib.cmd.search")

local p = io.popen("uname -s")
local HOST_OS = p:read("*l")
p:close()

describe("search.run", function()
  local home, vault

  local function opts()
    return config.validate(
      { vaults = { { name = "v", path = vault } }, editor = { "$EDITOR" }, templates = "tpl" },
      function() end
    )
  end

  local function fake(answers)
    return helper.fake_rex({ env = { HOME = home }, uname = HOST_OS, answers = answers })
  end

  local function opened(f)
    for _, c in ipairs(f.calls) do
      if c.name == "new_layer" then
        return c.args.layout.options.command[5]
      end
    end
  end

  before_each(function()
    home = helper.tmpdir()
    vault = home .. "/vault"
    helper.write(vault .. "/a.md", "Foo bar\nfoo again\n")
    helper.write(vault .. "/sub/b: c.md", "x\n   foo  \n")
    helper.write(vault .. "/tpl/t.md", "foo")
    helper.write(vault .. "/.obsidian/x.md", "foo")
    helper.write(vault .. "/none.md", "nothing")
    helper.write(vault .. "/re.md", "axb [x]")
    os.execute("touch -t 202601010000 '" .. vault .. "/a.md'")
    os.execute("touch -t 202602010000 '" .. vault .. "/sub/b: c.md'")
  end)
  after_each(function()
    helper.restore()
  end)

  it("lists matching notes with their first matching line", function()
    local f = fake({ "FOO", "1" })
    search.run(opts(), {}, {})
    local pick = f.prompts[2]
    assert.equal("Obsidian: Search Notes", pick.title)
    assert.equal('2 notes contain "FOO"', pick.placeholder)
    assert.equal(2, #pick.items)
    assert.equal("b: c", pick.items[1].title)
    assert.equal("foo", pick.items[1].subtitle)
    assert.equal("a", pick.items[2].title)
    assert.equal("Foo bar", pick.items[2].subtitle)
  end)

  it("matches text literally", function()
    fake({ "a.b" })
    assert.has_error(function()
      search.run(opts(), {}, {})
    end, 'No notes contain "a.b"')
    local f = fake({ "[x]", "1" })
    search.run(opts(), {}, {})
    assert.equal("re", f.prompts[2].items[1].title)
  end)

  it("says when nothing matches", function()
    fake({})
    assert.has_error(function()
      search.run(opts(), {}, { text = "zzz" })
    end, 'No notes contain "zzz"')
  end)

  it("searches for a text that rex do turned into a number", function()
    helper.write(vault .. "/n.md", "due 2026\n")
    fake({})
    local res = search.run(opts(), { origin = "cli" }, { text = 2026 })
    assert.same({ matches = { { path = "n.md", line = 1, text = "due 2026" } }, total = 1 }, res)
  end)

  it("opens the pick", function()
    local f = fake({ "foo", "1" })
    search.run(opts(), {}, {})
    assert.equal(vault .. "/sub/b: c.md", opened(f))
    local labelled
    for _, c in ipairs(f.calls) do
      if c.name == "set_block_label" then
        labelled = c.args.label
      end
    end
    assert.equal("v: sub/b: c.md", labelled)
  end)

  it("returns matches from rex do", function()
    local f = fake({})
    local res = search.run(opts(), { origin = "cli" }, { text = "foo" })
    assert.same({
      matches = {
        { path = "sub/b: c.md", line = 2, text = "   foo  " },
        { path = "a.md", line = 1, text = "Foo bar" },
      },
      total = 2,
    }, res)
    assert.equal(0, #f.prompts)
    assert.has_error(function()
      search.run(opts(), { origin = "cli" }, {})
    end, "Pass text=... to search from the command line.")
  end)

  it("an empty search does nothing", function()
    local f = fake({ "" })
    assert.is_nil(search.run(opts(), {}, {}))
    for _, argv in ipairs(f.execs) do
      assert.not_equal("find", argv[1])
    end
  end)
end)
