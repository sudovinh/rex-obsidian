-- luacheck: globals rex
local helper = require("spec.helper")
local config = require("rex-obsidian.lib.config")
local dates = require("rex-obsidian.lib.dates")
local fs = require("rex-obsidian.lib.fs")
local capture = require("rex-obsidian.lib.cmd.capture")

local NOW =
  os.date("*t", os.time({ year = 2026, month = 11, day = 27, hour = 14, min = 5, sec = 0 }))

local p = io.popen("uname -s")
local HOST_OS = p:read("*l")
p:close()

local function exists(path)
  local f = io.open(path, "rb")
  if f then
    f:close()
  end
  return f ~= nil
end

describe("capture.run", function()
  local home, vault, real_now

  local function opts(given)
    given = given or {}
    -- Existing tests skip the note question; the "asking" tests turn it on.
    if given.choose_location == nil then
      given.choose_location = false
    end
    given.vaults = { { name = "v", path = vault } }
    given.editor = { "vi" }
    return config.validate(given, function() end)
  end

  local function fake(answers)
    return helper.fake_rex({ env = { HOME = home }, uname = "Linux", answers = answers })
  end

  before_each(function()
    home = helper.tmpdir()
    vault = home .. "/vault"
    os.execute("mkdir -p '" .. vault .. "'")
    real_now = dates.now
    dates.now = function()
      return NOW
    end
  end)
  after_each(function()
    dates.now = real_now
    helper.restore()
  end)

  it("appends the entry to today's daily note at the vault root", function()
    local f = fake({ "hello" })
    capture.run(opts(), {}, {})
    assert.equal("- 14:05 hello\n", helper.read(vault .. "/2026-11-27.md"))
    assert.equal("Obsidian: Capture", f.prompts[1].title)
  end)

  it("inserts under a heading by replacing the file", function()
    fake({ "hello" })
    helper.write(vault .. "/2026-11-27.md", "## Log\n- old\n## Other\n")
    local replace = spy.on(fs, "replace")
    capture.run(opts({ capture = { heading = "## Log" } }), {}, {})
    assert.spy(replace).was.called(1)
    replace:revert()
    assert.equal("## Log\n- old\n- 14:05 hello\n## Other\n", helper.read(vault .. "/2026-11-27.md"))
  end)

  it("indents the lines after the first and skips the prompt", function()
    local f = fake({})
    capture.run(opts(), {}, { text = "a\nb" })
    assert.equal("- 14:05 a\n  b\n", helper.read(vault .. "/2026-11-27.md"))
    assert.equal(0, #f.prompts)
  end)

  it("drops trailing newlines from the text", function()
    fake({})
    capture.run(opts(), {}, { text = "a\n\n" })
    assert.equal("- 14:05 a\n", helper.read(vault .. "/2026-11-27.md"))
  end)

  it("writes nothing for empty input or a cancelled prompt", function()
    fake({ "", { nil, "cancelled" } })
    helper.write(vault .. "/T/Daily.md", "# {{title}}\n")
    local o = opts({ daily = { template = "T/Daily" } })
    capture.run(o, {}, {})
    capture.run(o, {}, {})
    assert.is_false(exists(vault .. "/2026-11-27.md"))
  end)

  it("refuses an offloaded iCloud daily note before asking and creates nothing", function()
    local f = fake({ "hello" })
    helper.write(vault .. "/.2026-11-27.md.icloud", "")
    assert.has_error(function()
      capture.run(opts(), {}, {})
    end, "2026-11-27.md is offloaded to iCloud. Download it in Finder first.")
    assert.is_false(exists(vault .. "/2026-11-27.md"))
    assert.equal(0, #f.prompts)
  end)

  it("refuses an offloaded iCloud target before asking", function()
    local f = fake({ "hello" })
    helper.write(vault .. "/Work/.Log.md.icloud", "")
    assert.has_error(function()
      capture.run(opts(), {}, {}, { target = "Work/Log" })
    end, "Work/Log.md is offloaded to iCloud. Download it in Finder first.")
    assert.equal(0, #f.prompts)
  end)

  it("fails before asking when today's note comes from QuickAdd", function()
    local f = fake({ "hello" })
    assert.has_error(
      function()
        capture.run(opts({ daily = { quickadd = "Open Daily" } }), {}, {})
      end,
      "Today's note comes from QuickAdd. Run Obsidian: Today first, or set "
        .. "daily.folder and daily.format to where QuickAdd puts it."
    )
    assert.is_false(exists(vault .. "/2026-11-27.md"))
    assert.equal(0, #f.prompts)
  end)

  it("writes to today's QuickAdd note once it exists", function()
    fake({ "hello" })
    helper.write(vault .. "/Days/2026-11-27.md", "# Today\n")
    capture.run(opts({ daily = { folder = "Days", quickadd = "Open Daily" } }), {}, {})
    assert.equal("# Today\n- 14:05 hello\n", helper.read(vault .. "/Days/2026-11-27.md"))
  end)

  it("creates a missing daily note from its template first", function()
    fake({ "hello" })
    helper.write(vault .. "/T/Daily.md", "# {{title}}\n")
    capture.run(opts({ daily = { folder = "Days", template = "T/Daily" } }), {}, {})
    assert.equal("# 2026-11-27\n- 14:05 hello\n", helper.read(vault .. "/Days/2026-11-27.md"))
  end)

  it("reports a Templater daily template without failing the capture", function()
    local f = fake({ "hello" })
    helper.write(vault .. "/T/Daily.md", "<% tp.date.now() %>")
    local notice = "Created 2026-11-27.md without its template: the daily template uses "
      .. "Templater, which needs Obsidian. Set daily.quickadd to run a QuickAdd choice instead."
    local result = capture.run(opts({ daily = { template = "T/Daily" } }), {}, {})
    assert.same({ note = "2026-11-27.md", notice = notice }, result)
    assert.equal("- 14:05 hello\n", helper.read(vault .. "/2026-11-27.md"))
    assert.same({ level = "warn", msg = "rex-obsidian: " .. notice }, f.logs[#f.logs])
  end)

  it("merges a custom action's partial capture over the defaults", function()
    fake({ "hello" })
    capture.run(opts({ capture = { heading = "## Log" } }), {}, {}, { target = "Work/Log" })
    assert.equal("## Log\n- 14:05 hello\n", helper.read(vault .. "/Work/Log.md"))
  end)

  it("refuses a non-Markdown target before asking", function()
    local f = fake({ "hello" })
    helper.write(vault .. "/Board.canvas", "{}")
    assert.has_error(function()
      capture.run(opts(), {}, {}, { target = "Board.canvas" })
    end, "Capture target Board.canvas must be a Markdown note.")
    assert.equal("{}", helper.read(vault .. "/Board.canvas"))
    assert.equal(0, #f.prompts)
  end)

  it("refuses a target outside the vault before asking", function()
    local f = fake({ "hello" })
    assert.has_error(function()
      capture.run(opts(), {}, {}, { target = "../out.md" })
    end, "Capture target ../out.md: Path is outside the vault.")
    assert.equal(0, #f.prompts)
  end)

  it("uses the given vault for custom actions", function()
    fake({ "hello" })
    local other = home .. "/other"
    os.execute("mkdir -p '" .. other .. "'")
    local o = config.validate({
      vaults = { { name = "v", path = vault }, { name = "w", path = other } },
      editor = { "vi" },
    }, function() end)
    capture.run(o, {}, {}, nil, "w")
    assert.equal("- 14:05 hello\n", helper.read(other .. "/2026-11-27.md"))
  end)

  it("fails instead of prompting from the command line", function()
    local f = fake({ "hello" })
    assert.has_error(function()
      capture.run(opts(), { origin = "cli" }, {})
    end, "Pass text=... to capture from the command line.")
    assert.equal(0, #f.prompts)
  end)

  it("captures a task with the task format", function()
    local f = fake({ "buy milk" })
    capture.task(opts(), {}, {})
    assert.equal("- [ ] buy milk\n", helper.read(vault .. "/2026-11-27.md"))
    assert.equal("Obsidian: Capture Task", f.prompts[1].title)
  end)

  describe("asking which note", function()
    -- Listing notes runs the host's find, so the fake must report the host OS.
    local function fake_host(answers)
      return helper.fake_rex({ env = { HOME = home }, uname = HOST_OS, answers = answers })
    end

    before_each(function()
      helper.write(vault .. "/n1.md", "old\n")
    end)

    it("asks for a note before the text", function()
      local f = fake_host({ "daily", "hello" })
      capture.run(opts({ choose_location = true }), {}, {})
      assert.equal("Obsidian: Capture: Note", f.prompts[1].title)
      assert.equal("Obsidian: Capture", f.prompts[2].title)
      assert.equal("- 14:05 hello\n", helper.read(vault .. "/2026-11-27.md"))
    end)

    it("captures to a picked note", function()
      fake_host({ "1", "hello" })
      capture.run(opts({ choose_location = true }), {}, {})
      assert.equal("old\n- 14:05 hello\n", helper.read(vault .. "/n1.md"))
    end)

    it("creates a typed new note with only the entry", function()
      fake_host({ { text = "ideas/new" }, "hello" })
      capture.run(opts({ choose_location = true }), {}, {})
      assert.equal("- 14:05 hello\n", helper.read(vault .. "/ideas/new.md"))
    end)

    it("never asks when the action pins a target", function()
      local f = fake_host({ "hello" })
      capture.run(opts({ choose_location = true }), {}, {}, { target = "Log.md" })
      assert.equal(1, #f.prompts)
      assert.equal("- 14:05 hello\n", helper.read(vault .. "/Log.md"))
    end)

    it("note= skips the question", function()
      local f = fake_host({})
      capture.run(opts({ choose_location = true }), {}, { note = "n1", text = "hi" })
      assert.equal(0, #f.prompts)
      assert.equal("old\n- 14:05 hi\n", helper.read(vault .. "/n1.md"))
    end)

    it("uses capture.target from the command line", function()
      local f = fake_host({})
      capture.run(
        opts({ choose_location = true, capture = { target = "Log.md" } }),
        { origin = "cli" },
        { text = "hi" }
      )
      assert.equal(0, #f.prompts)
      assert.equal("- 14:05 hi\n", helper.read(vault .. "/Log.md"))
    end)

    it("refuses an uncreatable daily note before asking for text", function()
      local f = fake_host({ "daily", "hello" })
      assert.has_error(function()
        capture.run(opts({ choose_location = true, daily = { quickadd = "Open Daily" } }), {}, {})
      end)
      assert.equal(1, #f.prompts)
    end)

    it("captures a task to a picked note", function()
      local f = fake_host({ "1", "buy milk" })
      capture.task(opts({ choose_location = true }), {}, {})
      assert.equal("Obsidian: Capture Task: Note", f.prompts[1].title)
      assert.equal("old\n- [ ] buy milk\n", helper.read(vault .. "/n1.md"))
    end)
  end)
end)
