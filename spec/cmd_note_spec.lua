-- luacheck: globals rex
local helper = require("spec.helper")
local config = require("rex-obsidian.lib.config")
local dates = require("rex-obsidian.lib.dates")
local note = require("rex-obsidian.lib.cmd.note")

local NOW =
  os.date("*t", os.time({ year = 2026, month = 11, day = 27, hour = 14, min = 5, sec = 0 }))

local function exists(path)
  local f = io.open(path, "rb")
  if f then
    f:close()
  end
  return f ~= nil
end

local function count(calls, name)
  local n = 0
  for _, c in ipairs(calls) do
    if c.name == name then
      n = n + 1
    end
  end
  return n
end

local function ok(stdout)
  return { code = 0, stdout = stdout or "", stderr = "", ok = true, timed_out = false }
end

describe("note commands", function()
  local home, vault, real_now

  local function opts(given)
    given = given or {}
    given.vaults = { { name = "v", path = vault } }
    given.editor = { "$EDITOR" }
    return config.validate(given, function() end)
  end

  local function fake(answers, extra)
    extra = extra or {}
    return helper.fake_rex({
      env = extra.env or { HOME = home },
      uname = extra.uname or "Linux",
      answers = answers,
      exec = extra.exec,
    })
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

  describe("today", function()
    it("creates a dated note in subfolders from the format and opens it", function()
      local f = fake({})
      note.today(opts({ daily = { folder = "Journal", format = "YYYY/MM/YYYY-MM-DD" } }), {})
      assert.equal("", helper.read(vault .. "/Journal/2026/11/2026-11-27.md"))
      assert.equal(vault .. "/Journal/2026/11/2026-11-27.md", opened(f))
    end)

    it("treats a daily folder of '/' as the vault root", function()
      local f = fake({})
      helper.write(vault .. "/.obsidian/daily-notes.json", '{"folder": "/"}')
      note.today(opts(), {})
      assert.equal("", helper.read(vault .. "/2026-11-27.md"))
      assert.equal(vault .. "/2026-11-27.md", opened(f))
    end)

    it("does not title-clean the formatted daily path", function()
      fake({})
      local run = { vault = { path = vault }, now = NOW }
      run.settings = { daily = { folder = "", format = "[Q:]YYYY" } }
      assert.equal("Q:2026.md", note.daily_path(run))
    end)

    it("fills a daily template's dates in the daily format", function()
      fake({})
      helper.write(vault .. "/T/Daily.md", "{{date}} < {{tomorrow}}, after {{yesterday}}")
      note.today(opts({ daily = { format = "DD.MM.YYYY", template = "T/Daily" } }), {})
      assert.equal(
        "27.11.2026 < 28.11.2026, after 26.11.2026",
        helper.read(vault .. "/27.11.2026.md")
      )
    end)

    it("creates a Templater daily note empty, opens it, then says why", function()
      local f = fake({})
      helper.write(vault .. "/T/Daily.md", "<% tp.date.now() %>")
      assert.has_error(
        function()
          note.today(opts({ daily = { template = "T/Daily" } }), {})
        end,
        "Created 2026-11-27.md without its template: the daily template uses Templater, "
          .. "which needs Obsidian. Set daily.quickadd to run a QuickAdd choice instead."
      )
      assert.equal("", helper.read(vault .. "/2026-11-27.md"))
      assert.equal(1, count(f.calls, "new_layer"))
    end)

    it("hands a daily.quickadd choice to Obsidian and creates nothing", function()
      local f = fake({}, {
        uname = "Darwin",
        exec = function(argv)
          if argv[1] == "open" or argv[1] == "sh" then
            return ok()
          end
        end,
      })
      helper.write(
        home .. "/Library/Application Support/obsidian/obsidian.json",
        helper.json.encode({ vaults = { abc123 = { path = vault } } })
      )
      note.today(opts({ daily = { quickadd = "Open Daily" } }), {})
      local last = f.execs[#f.execs]
      assert.same({ "open", "obsidian://quickadd?vault=abc123&choice=Open%20Daily" }, last)
      assert.is_false(exists(vault .. "/2026-11-27.md"))
      assert.equal(0, count(f.calls, "new_layer"))
    end)

    it("refuses daily.quickadd when QuickAdd is turned off", function()
      local f = fake({})
      assert.has_error(function()
        note.today(opts({ quickadd = false, daily = { quickadd = "Open Daily" } }), {})
      end, "QuickAdd is turned off in setup{}.")
      assert.is_false(exists(vault .. "/2026-11-27.md"))
      assert.equal(0, count(f.calls, "new_layer"))
    end)

    it("hands off to QuickAdd even when today's note exists", function()
      local f = fake({}, {
        uname = "Darwin",
        exec = function(argv)
          if argv[1] == "open" or argv[1] == "sh" then
            return ok()
          end
        end,
      })
      helper.write(
        home .. "/Library/Application Support/obsidian/obsidian.json",
        helper.json.encode({ vaults = { abc123 = { path = vault } } })
      )
      helper.write(vault .. "/2026-11-27.md", "# Today\n")
      note.today(opts({ daily = { quickadd = "Open Daily" } }), {})
      local last = f.execs[#f.execs]
      assert.same({ "open", "obsidian://quickadd?vault=abc123&choice=Open%20Daily" }, last)
      assert.equal(0, count(f.calls, "new_layer"))
    end)
  end)

  describe("new", function()
    local function templates_vault()
      helper.write(
        vault .. "/.obsidian/core-plugins.json",
        helper.json.encode({ templates = true })
      )
      helper.write(vault .. "/.obsidian/templates.json", helper.json.encode({ folder = "Tpl" }))
      helper.write(
        vault .. "/.obsidian/app.json",
        helper.json.encode({ newFileLocation = "folder", newFileFolderPath = "Inbox" })
      )
      helper.write(vault .. "/Tpl/Meeting.md", "# {{title}}\n{{date}}")
      helper.write(vault .. "/Tpl/Fancy.md", "<% tp.file.title %>")
    end

    it("creates a titled note from a template at the app.json location and opens it", function()
      templates_vault()
      local f = fake({ "Inbox", "My: Idea", "Meeting.md" })
      note.new(opts(), {}, {})
      assert.equal("# My Idea\n2026-11-27", helper.read(vault .. "/Inbox/My Idea.md"))
      assert.equal(vault .. "/Inbox/My Idea.md", opened(f))
      local items = f.prompts[3].items
      assert.same({ id = "none", title = "No template" }, items[1])
      assert.same({ id = "Fancy.md", title = "Fancy", detail = "Templater" }, items[2])
      assert.same({ id = "Meeting.md", title = "Meeting" }, items[3])
    end)

    describe("folder", function()
      before_each(function()
        os.execute("mkdir -p '" .. vault .. "/Meetings' '" .. vault .. "/Ideas'")
      end)

      it("asks for a folder before the title", function()
        local f = fake({ "Meetings", "Standup" })
        note.new(opts(), {}, {})
        assert.is_true(f.prompts[1].allow_other)
        assert.equal("Obsidian: New Note: Folder", f.prompts[1].title)
        assert.equal("Note title", f.prompts[2].placeholder)
        assert.is_true(exists(vault .. "/Meetings/Standup.md"))
      end)

      it("does nothing when the folder question is cancelled", function()
        local f = fake({ { nil, "cancelled" } })
        note.new(opts(), {}, {})
        assert.equal(1, #f.prompts)
      end)

      it("pinned folder never asks", function()
        local f = fake({ "Standup" })
        note.new(opts(), {}, {}, { folder = "Meetings" })
        assert.equal(1, #f.prompts)
        assert.is_true(exists(vault .. "/Meetings/Standup.md"))
      end)

      it("folder= skips the question", function()
        local f = fake({ "Standup" })
        note.new(opts(), {}, { folder = "Ideas" })
        assert.equal(1, #f.prompts)
        assert.is_true(exists(vault .. "/Ideas/Standup.md"))
      end)

      it("creates a missing default folder", function()
        helper.write(
          vault .. "/.obsidian/app.json",
          helper.json.encode({ newFileLocation = "folder", newFileFolderPath = "Inbox" })
        )
        fake({})
        note.new(opts(), { origin = "cli" }, { title = "x" })
        assert.is_true(exists(vault .. "/Inbox/x.md"))
      end)
    end)

    it("lists templates when find exits non-zero, and logs it", function()
      templates_vault()
      local argv_seen
      local f = fake({ "Idea", "Meeting.md" }, {
        exec = function(argv)
          if argv[1] == "find" then
            argv_seen = argv
            return {
              code = 1,
              stdout = vault .. "/Tpl/Meeting.md\n",
              stderr = "find: Tpl/private: Permission denied",
              ok = false,
              timed_out = false,
            }
          end
        end,
      })
      note.new(opts(), {}, { folder = "Inbox" })
      assert.same({ "find", "-H", vault .. "/Tpl", "-name", "*.md" }, argv_seen)
      assert.equal("Meeting.md", f.prompts[2].items[2].id)
      assert.equal("# Idea\n2026-11-27", helper.read(vault .. "/Inbox/Idea.md"))
      assert.same({
        level = "warn",
        msg = "rex-obsidian: find exited 1: find: Tpl/private: Permission denied",
      }, f.logs[#f.logs])
    end)

    it("adds a number when the note exists", function()
      templates_vault()
      helper.write(vault .. "/Inbox/My Idea.md", "old")
      fake({ "My Idea", "" })
      note.new(opts(), {}, { folder = "Inbox" })
      assert.equal("", helper.read(vault .. "/Inbox/My Idea 1.md"))
      assert.equal("old", helper.read(vault .. "/Inbox/My Idea.md"))
    end)

    it("creates nothing when the template pick is cancelled", function()
      templates_vault()
      local f = fake({ "My Idea", { nil, "cancelled" } })
      note.new(opts(), {}, {})
      assert.is_false(exists(vault .. "/Inbox/My Idea.md"))
      assert.equal(0, count(f.calls, "new_layer"))
    end)

    it("skips the template pick without a templates folder", function()
      local f = fake({ "Plain" })
      note.new(opts(), {}, {})
      assert.equal("", helper.read(vault .. "/Plain.md"))
      assert.equal(1, #f.prompts)
    end)

    it("creates a Templater note empty, opens it, then says why", function()
      templates_vault()
      local f = fake({ "Inbox", "X", "Fancy.md" })
      assert.has_error(
        function()
          note.new(opts(), {}, {})
        end,
        "Created Inbox/X.md without template Fancy: it uses Templater, which needs Obsidian. "
          .. "Use a QuickAdd action for it instead."
      )
      assert.equal("", helper.read(vault .. "/Inbox/X.md"))
      assert.equal(1, count(f.calls, "new_layer"))
    end)

    it("uses a custom action's folder and template without asking", function()
      templates_vault()
      local f = fake({ "Standup" })
      note.new(opts(), {}, {}, { folder = "Meetings", template = "Meeting" })
      assert.equal("# Standup\n2026-11-27", helper.read(vault .. "/Meetings/Standup.md"))
      assert.equal(1, #f.prompts)
    end)

    it("takes title and template from args", function()
      templates_vault()
      local f = fake({})
      note.new(opts(), { origin = "cli" }, { title = "Args", template = "Meeting.md" })
      assert.equal("# Args\n2026-11-27", helper.read(vault .. "/Inbox/Args.md"))
      assert.equal(0, #f.prompts)
    end)

    it("fails instead of prompting for a title from the command line", function()
      fake({})
      assert.has_error(function()
        note.new(opts(), { origin = "cli" }, {})
      end, "Pass title=... to create a note from the command line.")
    end)

    it("raises when the custom template is missing", function()
      templates_vault()
      fake({ "Inbox", "Y" })
      assert.has_error(function()
        note.new(opts(), {}, {}, { template = "Nope" })
      end, "Template Nope.md not found.")
      assert.is_false(exists(vault .. "/Inbox/Y.md"))
    end)
  end)
end)
