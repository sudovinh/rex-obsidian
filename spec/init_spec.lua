-- luacheck: globals rex
local helper = require("spec.helper")
local dates = require("rex-obsidian.lib.dates")

local BUILTIN = {
  { "obsidian_capture", "Obsidian: Capture…" },
  { "obsidian_task", "Obsidian: Capture Task…" },
  { "obsidian_new", "Obsidian: New Note…" },
  { "obsidian_today", "Obsidian: Today" },
  { "obsidian_daily_prev", "Obsidian: Previous Daily Note" },
  { "obsidian_daily_next", "Obsidian: Next Daily Note" },
  { "obsidian_find", "Obsidian: Find Note…" },
  { "obsidian_search", "Obsidian: Search Notes…" },
  { "obsidian_tasks", "Obsidian: Open Tasks…" },
  { "obsidian_task_done", "Obsidian: Complete Task…" },
  { "obsidian_save_output", "Obsidian: Save Pane Output…" },
  { "obsidian_quickadd", "Obsidian: QuickAdd…" },
  { "obsidian_switch", "Obsidian: Switch Vault…" },
  { "obsidian_remove_vault", "Obsidian: Remove Vault…" },
  { "obsidian_editor", "Obsidian: Set Editor…" },
  { "obsidian_setup", "Obsidian: Set Up…" },
}

describe("init", function()
  local f, actions

  local function setup(opts)
    package.loaded["rex-obsidian"] = nil
    require("rex-obsidian").setup(opts)
  end

  -- A temp HOME with a QuickAdd vault, so every built-in shows on any machine.
  before_each(function()
    local home = helper.tmpdir()
    helper.write(home .. "/qa/.obsidian/community-plugins.json", '["quickadd"]')
    helper.write(
      home .. "/.config/rex/rex-obsidian.json",
      helper.json.encode({ version = 1, vaults = { { name = "qa", path = home .. "/qa" } } })
    )
    f = helper.fake_rex({ env = { HOME = home } })
    actions = {}
    rex.action = function(t)
      actions[#actions + 1] = t
    end
  end)
  after_each(function()
    helper.restore()
  end)

  it("registers the built-in actions", function()
    setup({})
    local got = {}
    for i, a in ipairs(actions) do
      got[i] = { a.name, a.title }
      assert.equal("Obsidian", a.category)
      assert.is_function(a.run)
    end
    assert.same(BUILTIN, got)
  end)

  it("leaves out QuickAdd when it is turned off", function()
    setup({ quickadd = false })
    assert.equal(#BUILTIN - 1, #actions)
    for _, a in ipairs(actions) do
      assert.not_equal("obsidian_quickadd", a.name)
    end
  end)

  it("registers custom actions after the built-ins", function()
    setup({
      actions = {
        { name = "work_log", title = "Capture to Work Log", capture = { target = "W.md" } },
        { name = "bad" },
      },
    })
    assert.equal(#BUILTIN + 1, #actions)
    local a = actions[#actions]
    assert.equal("work_log", a.name)
    assert.equal("Capture to Work Log", a.title)
    assert.equal("Obsidian", a.category)
  end)

  it("logs invalid options with a prefix and never raises", function()
    setup({ open_in = 3 })
    assert.equal(#BUILTIN, #actions)
    assert.equal("error", f.logs[1].level)
    assert.equal("rex-obsidian: ", f.logs[1].msg:sub(1, 14))
    for _, opts in ipairs({ "x", 5, { actions = "x" }, { vaults = 1, editor = {} } }) do
      setup(opts)
    end
  end)

  describe("registered runs", function()
    local home, vault, real_now

    local function ok()
      return { code = 0, stdout = "", stderr = "", ok = true, timed_out = false }
    end

    local function registered(name)
      for _, a in ipairs(actions) do
        if a.name == name then
          return a
        end
      end
    end

    before_each(function()
      home = helper.tmpdir()
      vault = home .. "/vault"
      os.execute("mkdir -p '" .. vault .. "'")
      f = helper.fake_rex({
        env = { HOME = home },
        uname = "Darwin",
        exec = function(argv)
          if argv[1] == "sh" or argv[1] == "open" then
            return ok()
          end
        end,
      })
      rex.action = function(t)
        actions[#actions + 1] = t
      end
      real_now = dates.now
      dates.now = function()
        return os.date("*t", os.time({ year = 2026, month = 11, day = 27, hour = 9, min = 0 }))
      end
    end)
    after_each(function()
      dates.now = real_now
    end)

    it("capture actions write through to the vault", function()
      setup({
        vaults = { { name = "v", path = vault } },
        editor = { "vi" },
        actions = {
          { name = "work_log", title = "Capture to Work Log", capture = { target = "W.md" } },
        },
      })
      registered("obsidian_capture").run({ origin = "cli" }, { text = "hi" })
      assert.equal("- 09:00 hi\n", helper.read(vault .. "/2026-11-27.md"))
      registered("work_log").run({ origin = "cli" }, { text = "hi" })
      assert.equal("- 09:00 hi\n", helper.read(vault .. "/W.md"))
      registered("obsidian_capture").run({ origin = "cli" }, { text = "yo", note = "ideas/x" })
      assert.equal("- 09:00 yo\n", helper.read(vault .. "/ideas/x.md"))
    end)

    it("shows QuickAdd only when a vault has the plugin turned on", function()
      setup({ vaults = { { name = "v", path = vault } } })
      assert.is_nil(registered("obsidian_quickadd"))
      helper.write(vault .. "/.obsidian/community-plugins.json", '["dataview", "quickadd"]')
      actions = {}
      setup({ vaults = { { name = "v", path = vault } } })
      assert.is_table(registered("obsidian_quickadd"))
    end)

    it("keeps custom QuickAdd actions without the plugin", function()
      setup({
        vaults = { { name = "v", path = vault } },
        actions = { { name = "task", title = "Capture Task", quickadd = "Capture Task" } },
      })
      assert.is_nil(registered("obsidian_quickadd"))
      assert.is_table(registered("task"))
    end)

    local function save_state(list)
      helper.write(
        home .. "/.config/rex/rex-obsidian.json",
        helper.json.encode({ version = 1, vaults = list, editor = { "vi" } })
      )
    end

    local function plain_vault(name, plugins)
      local path = home .. "/" .. name
      helper.write(path .. "/.obsidian/community-plugins.json", helper.json.encode(plugins))
      return path
    end

    it("reloads the config when Set Up adds the first QuickAdd vault", function()
      setup({})
      assert.is_nil(registered("obsidian_quickadd"))
      local v = home .. "/qa"
      assert(os.execute("cp -R spec/fixtures/vault '" .. v .. "'") == 0)
      helper.write(
        v .. "/.obsidian/plugins/periodic-notes/data.json",
        helper.json.encode({ daily = { enabled = true, folder = "d", format = "YYYY-MM-DD" } })
      )
      f = helper.fake_rex({
        env = { HOME = home },
        uname = "Darwin",
        answers = { v, "type", "nvim", "save" },
      })
      rex.action = function(t)
        actions[#actions + 1] = t
      end
      assert.is_true(registered("obsidian_setup").run({}, {}))
      assert.same({ { method = "server.config_reload", args = {} } }, f.server_calls)
    end)

    it("reloads the config when Remove Vault drops the last QuickAdd vault", function()
      save_state({
        { name = "qa", path = plain_vault("qa", { "quickadd" }) },
        { name = "other", path = plain_vault("other", {}) },
      })
      setup({})
      assert.is_table(registered("obsidian_quickadd"))
      registered("obsidian_remove_vault").run({ origin = "cli" }, { vault = "qa" })
      assert.equal(1, #f.server_calls)
    end)

    it("does not reload when QuickAdd stays the same", function()
      save_state({
        { name = "qa", path = plain_vault("qa", { "quickadd" }) },
        { name = "other", path = plain_vault("other", {}) },
      })
      setup({})
      registered("obsidian_remove_vault").run({ origin = "cli" }, { vault = "other" })
      registered("obsidian_switch").run({ origin = "cli" }, { vault = "qa" })
      assert.equal(0, #f.server_calls)
    end)

    it("logs when the reload fails", function()
      save_state({ { name = "qa", path = plain_vault("qa", { "quickadd" }) } })
      f = helper.fake_rex({ env = { HOME = home }, uname = "Darwin", call_error = "nope" })
      rex.action = function(t)
        actions[#actions + 1] = t
      end
      setup({})
      registered("obsidian_remove_vault").run({ origin = "cli" }, { vault = "qa" })
      assert.equal(1, #f.server_calls)
      assert.truthy(f.logs[#f.logs].msg:find("rex config reload", 1, true))
    end)

    it("custom QuickAdd actions take named values from the command line", function()
      assert(
        os.execute("rm -rf '" .. vault .. "' && cp -R spec/fixtures/vault '" .. vault .. "'") == 0
      )
      local file = vault .. "/.obsidian/plugins/quickadd/data.json"
      local data = helper.json.decode(helper.read(file))
      data.choices[4].captureTo = "Inbox/{{VALUE:project}}.md"
      helper.write(file, helper.json.encode(data))
      helper.write(
        home .. "/Library/Application Support/obsidian/obsidian.json",
        helper.json.encode({ vaults = { id9 = { path = vault } } })
      )
      setup({
        vaults = { { name = "v", path = vault } },
        editor = { "vi" },
        actions = { { name = "task", title = "Capture Task", quickadd = "Capture Task" } },
      })
      registered("task").run({ origin = "cli" }, { value_project = "Rex" })
      assert.same(
        { "open", "obsidian://quickadd?vault=id9&choice=Capture%20Task&value-project=Rex" },
        f.execs[#f.execs]
      )
    end)

    -- Rex's KEY=VALUE parser rejects names a schema doesn't list, so these list none.
    it("QuickAdd actions declare no fixed argument names", function()
      helper.write(vault .. "/.obsidian/community-plugins.json", '["quickadd"]')
      setup({
        vaults = { { name = "v", path = vault } },
        actions = { { name = "task", title = "Capture Task", quickadd = "Capture Task" } },
      })
      assert.same({ type = "object" }, registered("obsidian_quickadd").args)
      assert.same({ type = "object" }, registered("task").args)
    end)

    it("New Note and Save Pane Output declare a folder argument", function()
      setup({})
      assert.same(
        { title = "string?", template = "string?", folder = "string?" },
        registered("obsidian_new").args
      )
      assert.same(
        { title = "string?", folder = "string?" },
        registered("obsidian_save_output").args
      )
    end)

    it("QuickAdd takes a choice typed as a number", function()
      assert(
        os.execute("rm -rf '" .. vault .. "' && cp -R spec/fixtures/vault '" .. vault .. "'") == 0
      )
      local file = vault .. "/.obsidian/plugins/quickadd/data.json"
      local data = helper.json.decode(helper.read(file))
      data.choices[4].name = "2026"
      helper.write(file, helper.json.encode(data))
      helper.write(
        home .. "/Library/Application Support/obsidian/obsidian.json",
        helper.json.encode({ vaults = { id9 = { path = vault } } })
      )
      setup({ vaults = { { name = "v", path = vault } }, editor = { "vi" } })
      registered("obsidian_quickadd").run({ origin = "cli" }, { choice = 2026 })
      assert.same({ "open", "obsidian://quickadd?vault=id9&choice=2026" }, f.execs[#f.execs])
    end)

    -- rex do <script> --action reports origin "api"; it can't answer prompts either.
    it("fails instead of prompting under the api origin", function()
      f = helper.fake_rex({
        env = { HOME = home },
        uname = "Darwin",
        session = {
          describe_block = { block = { creator_name = "com.superlogical.terminal" } },
        },
        block = { format = { content = "out\n" } },
      })
      rex.action = function(t)
        actions[#actions + 1] = t
      end
      helper.write(
        home .. "/.config/rex/rex-obsidian.json",
        helper.json.encode({
          version = 1,
          vaults = { { name = "a", path = vault }, { name = "b", path = vault } },
          editor = { "vi" },
        })
      )
      helper.write(vault .. "/.obsidian/community-plugins.json", '["quickadd"]')
      setup({})
      local api = { origin = "api", block_id = "block:1" }
      for _, c in ipairs({
        { "obsidian_capture", "Pass text=" },
        { "obsidian_new", "Pass title=" },
        { "obsidian_save_output", "Pass title=" },
        { "obsidian_find", "Find Note needs a Rex app" },
        { "obsidian_quickadd", "QuickAdd needs a Rex app" },
        { "obsidian_switch", "Switch Vault needs vault=" },
      }) do
        local passed, err = pcall(registered(c[1]).run, api, {})
        assert.is_false(passed, c[1])
        assert.equal(c[2], tostring(err):sub(1, #c[2]), c[1])
      end
      assert.equal(0, #f.prompts)
    end)

    it("does not start Set Up from the command line", function()
      setup({})
      for _, origin in ipairs({ "cli", "api" }) do
        local run = registered("obsidian_capture").run
        local passed, err = pcall(run, { origin = origin }, { text = "x" })
        assert.is_false(passed)
        assert.equal("No vault is configured. Run Obsidian: Set Up.", err)
      end
      assert.equal(0, #f.prompts)
    end)

    it("switch saves the named vault as the default", function()
      local state = home .. "/.config/rex/rex-obsidian.json"
      helper.write(
        state,
        helper.json.encode({
          version = 1,
          default = "a",
          vaults = { { name = "a", path = "/a" }, { name = "b", path = "/b" } },
          editor = { "vi" },
        })
      )
      setup({})
      registered("obsidian_switch").run({ origin = "cli" }, { vault = "b" })
      assert.equal("b", helper.json.decode(helper.read(state)).default)
    end)
  end)

  it("never uses process or protected-call escape hatches", function()
    local p = assert(io.popen("find lua init.lua -name '*.lua'"))
    local files = {}
    for line in p:lines() do
      files[#files + 1] = line
    end
    p:close()
    assert.is_true(#files > 10)
    for _, file in ipairs(files) do
      local text = helper.read(file)
      for _, bad in ipairs({ "io.popen", "os.execute", "rex.invoke", "pcall(", "xpcall(" }) do
        assert.is_nil(text:find(bad, 1, true), file .. " contains " .. bad)
      end
    end
  end)

  it("exposes the version of the newest CHANGELOG entry", function()
    package.loaded["rex-obsidian"] = nil
    local newest = helper.read("CHANGELOG.md"):match("\n## (%d+%.%d+%.%d+)")
    assert.equal(newest, require("rex-obsidian").version)
  end)
end)
