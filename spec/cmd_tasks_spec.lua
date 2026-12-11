-- luacheck: globals rex
local helper = require("spec.helper")
local config = require("rex-obsidian.lib.config")
local tasks = require("rex-obsidian.lib.cmd.tasks")

local p = io.popen("uname -s")
local HOST_OS = p:read("*l")
p:close()

describe("tasks", function()
  local home, vault

  local function opts(editor)
    return config.validate({
      vaults = { { name = "v", path = vault } },
      editor = editor or { "nvim" },
      templates = "tpl",
    }, function() end)
  end

  local function fake(answers)
    return helper.fake_rex({ env = { HOME = home }, uname = HOST_OS, answers = answers })
  end

  local function opened(f)
    for _, c in ipairs(f.calls) do
      if c.name == "new_layer" then
        return c.args.layout.options.command
      end
    end
  end

  before_each(function()
    home = helper.tmpdir()
    vault = home .. "/vault"
    helper.write(vault .. "/a.md", "# A\n- [ ] first\n- [x] done\n  1. [ ] Second one\n")
    helper.write(vault .. "/sub/b.md", "text\r\n* [ ] call Sam\r\n")
    helper.write(vault .. "/tpl/t.md", "- [ ] template task\n")
    helper.write(vault .. "/.obsidian/x.md", "- [ ] hidden\n")
    helper.write(vault .. "/none.md", "- [/] in progress\n-\194\160[ ] nbsp\n")
    os.execute("touch -t 202601010000 '" .. vault .. "/a.md'")
    os.execute("touch -t 202602010000 '" .. vault .. "/sub/b.md'")
  end)
  after_each(function()
    helper.restore()
  end)

  describe("open", function()
    it("lists open tasks, newest note first, in line order", function()
      local f = fake({ "2" })
      tasks.open(opts(), {}, {})
      local pick = f.prompts[1]
      assert.equal("Obsidian: Open Tasks", pick.title)
      assert.equal("3 open tasks", pick.placeholder)
      assert.same({ "call Sam", "first", "Second one" }, {
        pick.items[1].title,
        pick.items[2].title,
        pick.items[3].title,
      })
      assert.equal("b", pick.items[1].subtitle)
    end)

    it("opens the pick at its line", function()
      local f = fake({ "3" })
      tasks.open(opts(), {}, {})
      assert.same({ "nvim", "+4", vault .. "/a.md" }, opened(f))
    end)

    it("shows empty tasks with a placeholder title", function()
      helper.write(vault .. "/sub/b.md", "- [ ]\n")
      local f = fake({})
      tasks.open(opts(), {}, {})
      assert.equal("(empty task)", f.prompts[1].items[1].title)
    end)

    it("opens without a line for other editors", function()
      local f = fake({ "3" })
      tasks.open(opts({ "hx" }), {}, {})
      assert.same({ "hx", vault .. "/a.md" }, opened(f))
      f = fake({ "3" })
      tasks.open(opts({ "nvim", "--" }), {}, {})
      assert.same({ "nvim", "--", vault .. "/a.md" }, opened(f))
    end)

    it("returns tasks from rex do, filtered by text", function()
      local f = fake({})
      local res = tasks.open(opts(), { origin = "cli" }, { text = "SECOND" })
      assert.same({ tasks = { { path = "a.md", line = 4, text = "Second one" } }, total = 1 }, res)
      assert.equal(0, #f.prompts)
    end)

    it("filters by a text that rex do turned into a number", function()
      helper.write(vault .. "/n.md", "- [ ] pay 2026\n")
      fake({})
      local res = tasks.open(opts(), { origin = "cli" }, { text = 2026 })
      assert.same({ tasks = { { path = "n.md", line = 1, text = "pay 2026" } }, total = 1 }, res)
    end)

    it("says when nothing matches", function()
      fake({})
      local res = tasks.open(opts(), { origin = "cli" }, { text = "zzz" })
      assert.same({ tasks = {}, total = 0 }, res)
      assert.has_error(function()
        tasks.open(opts(), {}, { text = "zzz" })
      end, 'No open tasks match "zzz"')
      helper.write(vault .. "/a.md", "")
      helper.write(vault .. "/sub/b.md", "")
      assert.has_error(function()
        tasks.open(opts(), {}, {})
      end, "No open tasks")
    end)
  end)

  describe("done", function()
    it("checks the picked task", function()
      fake({ "1" })
      tasks.done(opts(), {}, {})
      assert.equal("text\r\n* [x] call Sam\r\n", helper.read(vault .. "/sub/b.md"))
    end)

    it("checks a task by path and line from rex do", function()
      fake({})
      local res = tasks.done(opts(), { origin = "cli" }, { path = "a.md", line = 4 })
      assert.same({ path = "a.md", line = 4, text = "Second one" }, res)
      assert.equal(
        "# A\n- [ ] first\n- [x] done\n  1. [x] Second one\n",
        helper.read(vault .. "/a.md")
      )
    end)

    it("refuses bad arguments and lines that changed", function()
      fake({})
      local cli = { origin = "cli" }
      local usage = "Pass path=... and line=... to complete a task from the command line."
      for _, args in ipairs({ {}, { path = "a.md" }, { line = 2 }, { path = "a.md", line = 0 } }) do
        assert.has_error(function()
          tasks.done(opts(), cli, args)
        end, usage)
      end
      assert.has_error(function()
        tasks.done(opts(), cli, { path = "a.md", line = 3 })
      end, "a.md: line 3 is not an open task")
      assert.has_error(function()
        tasks.done(opts(), cli, { path = "../x.md", line = 1 })
      end, "../x.md: Path is outside the vault.")
      assert.has_error(function()
        tasks.done(opts(), cli, { path = "gone.md", line = 1 })
      end, "No note at gone.md")
      assert.has_error(function()
        tasks.done(opts(), cli, { path = "c.canvas", line = 1 })
      end, "c.canvas is not a Markdown note.")
      helper.write(vault .. "/README", "- [ ] not a note\n")
      assert.has_error(function()
        tasks.done(opts(), cli, { path = "README", line = 1 })
      end, "README is not a Markdown note.")
    end)

    it("refuses when the line now holds a different task", function()
      fake({})
      assert.has_error(function()
        tasks.done(opts(), { origin = "cli" }, { path = "a.md", line = 2, text = "call Sam" })
      end, 'a.md: line 2 is now "first", not "call Sam"')
      assert.equal(
        "# A\n- [ ] first\n- [x] done\n  1. [ ] Second one\n",
        helper.read(vault .. "/a.md")
      )
    end)
  end)
end)
