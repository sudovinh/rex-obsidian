-- luacheck: globals rex
local helper = require("spec.helper")
local config = require("rex-obsidian.lib.config")
local qa_cmd = require("rex-obsidian.lib.cmd.quickadd")

local function ok()
  return { code = 0, stdout = "", stderr = "", ok = true, timed_out = false }
end

local function missing()
  return { code = 1, stdout = "", stderr = "", ok = false, timed_out = false }
end

describe("quickadd command", function()
  local home

  -- `have` lists the programs `command -v` finds.
  local function fake(have)
    local set = {}
    for _, name in ipairs(have or {}) do
      set[name] = true
    end
    return helper.fake_rex({
      exec = function(argv)
        if argv[1] == "sh" and argv[3] == 'command -v "$1"' then
          return set[argv[5]] and ok() or missing()
        end
        if argv[1] == "sh" then
          return ok()
        end
        if argv[1] == "open" or argv[1] == "xdg-open" then
          return ok()
        end
      end,
    })
  end

  local function run(os_name, env, path)
    env = env or {}
    env.HOME = home
    path = path or "/notes/My Vault"
    return { vault = { name = "v", path = path }, env = env, os_name = os_name }
  end

  local function list_vault(file, path)
    helper.write(file, helper.json.encode({ vaults = { id9 = { path = path } } }))
  end

  before_each(function()
    home = helper.tmpdir()
  end)
  after_each(function()
    helper.restore()
  end)

  it("is reachable on macOS with open and a listed vault", function()
    fake({ "open" })
    list_vault(home .. "/Library/Application Support/obsidian/obsidian.json", "/notes/My Vault")
    assert.is_true((qa_cmd.reachable(run("Darwin"))))
  end)

  it("is not reachable on macOS without open", function()
    fake({})
    list_vault(home .. "/Library/Application Support/obsidian/obsidian.json", "/notes/My Vault")
    local yes, why = qa_cmd.reachable(run("Darwin"))
    assert.is_false(yes)
    assert.equal("open is not installed", why)
  end)

  it("needs a display on Linux", function()
    fake({ "xdg-open" })
    list_vault(home .. "/.config/obsidian/obsidian.json", "/notes/My Vault")
    local yes, why = qa_cmd.reachable(run("Linux"))
    assert.is_false(yes)
    assert.equal("no DISPLAY or WAYLAND_DISPLAY", why)
    assert.is_true((qa_cmd.reachable(run("Linux", { WAYLAND_DISPLAY = "wayland-0" }))))
    assert.is_true((qa_cmd.reachable(run("FreeBSD", { DISPLAY = ":0" }))))
  end)

  it("needs the vault listed in an obsidian.json", function()
    fake({ "open" })
    list_vault(home .. "/Library/Application Support/obsidian/obsidian.json", "/elsewhere")
    local yes, why = qa_cmd.reachable(run("Darwin"))
    assert.is_false(yes)
    assert.equal("Obsidian does not list this vault", why)
  end)

  it("is not reachable on other systems", function()
    fake({ "open" })
    assert.is_false((qa_cmd.reachable(run("Windows_NT"))))
  end)

  it("opens the QuickAdd URI with the vault id", function()
    local f = fake({ "xdg-open" })
    list_vault(home .. "/.config/obsidian/obsidian.json", "/notes/My Vault/")
    qa_cmd.open(run("Linux", { DISPLAY = ":0" }), "Capture Task", { { "project", "R&D" } })
    assert.same({
      {
        argv = {
          "xdg-open",
          "obsidian://quickadd?vault=id9&choice=Capture%20Task&value-project=R%26D",
        },
        opts = { detach = true },
      },
    }, f.starts)
    for _, argv in ipairs(f.execs) do
      assert.not_equal("xdg-open", argv[1])
    end
  end)

  it("reports an xdg-open that fails to start", function()
    helper.fake_rex({
      exec = function(argv)
        if argv[1] == "sh" then
          return ok()
        end
      end,
      start = function()
        return nil, "no such file"
      end,
    })
    list_vault(home .. "/.config/obsidian/obsidian.json", "/notes/My Vault")
    assert.has_error(function()
      qa_cmd.open(run("FreeBSD", { DISPLAY = ":0" }), "X", {})
    end, "Could not open Obsidian: no such file")
  end)

  it("reports an xdg-open that exits with an error, such as no obsidian:// handler", function()
    helper.fake_rex({
      exec = function(argv)
        if argv[1] == "sh" then
          return ok()
        end
      end,
      start = function()
        return {
          wait = function()
            return { code = 4, ok = false, stdout = "", stderr = "no handler" }
          end,
        }
      end,
    })
    list_vault(home .. "/.config/obsidian/obsidian.json", "/notes/My Vault")
    assert.has_error(function()
      qa_cmd.open(run("Linux", { DISPLAY = ":0" }), "X", {})
    end, "Could not open Obsidian: xdg-open exited 4: no handler")
  end)

  it("opens the URI with open on macOS", function()
    local f = fake({ "open" })
    list_vault(home .. "/Library/Application Support/obsidian/obsidian.json", "/notes/My Vault")
    qa_cmd.open(run("Darwin"), "X", {})
    assert.same({ "open", "obsidian://quickadd?vault=id9&choice=X" }, f.execs[#f.execs])
    assert.same({}, f.starts)
  end)

  it("raises when Obsidian can't be reached and logs why", function()
    local f = fake({ "open" })
    assert.has_error(function()
      qa_cmd.open(run("Darwin"), "X", {})
    end, "QuickAdd needs Obsidian on this machine")
    for _, argv in ipairs(f.execs) do
      assert.not_equal("open", argv[1])
    end
    assert.same({
      level = "warn",
      msg = "rex-obsidian: QuickAdd unavailable: Obsidian does not list this vault",
    }, f.logs[#f.logs])
  end)

  describe("run", function()
    local vault

    local function opts(given)
      given = given or {}
      given.vaults = { { name = "v", path = vault } }
      given.editor = { "vi" }
      return config.validate(given, function() end)
    end

    local function app(answers, uname, env)
      env = env or {}
      env.HOME = home
      return helper.fake_rex({
        env = env,
        uname = uname or "Darwin",
        answers = answers,
        exec = function(argv)
          if argv[1] == "sh" then
            return ok()
          end
          if argv[1] == "open" or argv[1] == "xdg-open" then
            return ok()
          end
        end,
      })
    end

    local function opened(f)
      for _, argv in ipairs(f.execs) do
        if argv[1] == "open" then
          return argv
        end
      end
    end

    before_each(function()
      vault = home .. "/vault"
      assert(os.execute("cp -R spec/fixtures/vault '" .. vault .. "'") == 0)
      local file = vault .. "/.obsidian/plugins/quickadd/data.json"
      local data = helper.json.decode(helper.read(file))
      data.choices[4].captureTo = "Inbox/{{VALUE:project}}.md"
      helper.write(file, helper.json.encode(data))
      list_vault(home .. "/Library/Application Support/obsidian/obsidian.json", vault)
    end)

    it("picks a choice, asks its named values, and opens it in Obsidian", function()
      local f = app({ "4", "Rex" })
      qa_cmd.run(opts(), {}, {})
      assert.same(
        { "open", "obsidian://quickadd?vault=id9&choice=Capture%20Task&value-project=Rex" },
        opened(f)
      )
      local first = f.prompts[1].items[1]
      assert.equal("New Person", first.title)
      assert.equal("Template", first.detail)
    end)

    it("opens a nested pick for a Multi choice", function()
      local f = app({ "5", "2" })
      qa_cmd.run(opts(), {}, {})
      local titles = {}
      for _, item in ipairs(f.prompts[2].items) do
        titles[#titles + 1] = item.title
      end
      assert.same({ "New Person", "New Meeting" }, titles)
      assert.same({ "open", "obsidian://quickadd?vault=id9&choice=New%20Meeting" }, opened(f))
    end)

    it("picks between choices that share a name, by position", function()
      local file = vault .. "/.obsidian/plugins/quickadd/data.json"
      local data = helper.json.decode(helper.read(file))
      data.choices = {
        { name = "Inbox", type = "Capture", captureTo = "a.md" },
        { name = "Inbox", type = "Capture", captureTo = "b.md" },
        {
          name = "Group",
          type = "Multi",
          choices = {
            { name = "Same", type = "Capture", captureTo = "c.md" },
            { name = "Same", type = "Capture", captureTo = "d.md" },
          },
        },
      }
      helper.write(file, helper.json.encode(data))
      local f = app({ "2" })
      qa_cmd.run(opts(), {}, {})
      assert.same({ "1", "2", "3" }, {
        f.prompts[1].items[1].id,
        f.prompts[1].items[2].id,
        f.prompts[1].items[3].id,
      })
      assert.same({ "open", "obsidian://quickadd?vault=id9&choice=Inbox" }, opened(f))
      f = app({ "3", "2" })
      qa_cmd.run(opts(), {}, {})
      assert.same({ "open", "obsidian://quickadd?vault=id9&choice=Same" }, opened(f))
      assert.equal("Same", f.prompts[2].items[2].title)
    end)

    it("logs duplicate names once", function()
      local f = app({ nil })
      qa_cmd.run(opts(), {}, {})
      local n = 0
      for _, l in ipairs(f.logs) do
        if l.msg:find("New Person", 1, true) then
          n = n + 1
        end
      end
      assert.equal(1, n)
      assert.is_nil(opened(f))
    end)

    it("raises when Obsidian can't be reached", function()
      local f = app({ "Capture Task" }, "Linux")
      list_vault(home .. "/.config/obsidian/obsidian.json", vault)
      assert.has_error(function()
        qa_cmd.run(opts(), {}, {})
      end, "QuickAdd needs Obsidian on this machine")
      assert.equal(0, #f.prompts)
      assert.equal(
        "rex-obsidian: QuickAdd unavailable: no DISPLAY or WAYLAND_DISPLAY",
        f.logs[#f.logs].msg
      )
    end)

    it("raises when QuickAdd is turned off or missing", function()
      app({})
      assert.has_error(function()
        qa_cmd.run(opts({ quickadd = false }), {}, {})
      end, qa_cmd.DISABLED)
      os.remove(vault .. "/.obsidian/plugins/quickadd/data.json")
      assert.has_error(function()
        qa_cmd.run(opts(), {}, {})
      end, qa_cmd.MISSING)
    end)

    it("says so when QuickAdd settings can't be parsed", function()
      app({})
      helper.write(vault .. "/.obsidian/plugins/quickadd/data.json", "{ nope")
      assert.has_error(function()
        qa_cmd.run(opts(), {}, {})
      end, "Could not read QuickAdd settings in this vault.")
    end)

    it("takes named values from command-line args for custom actions", function()
      local f = app({})
      qa_cmd.run_named(opts(), { origin = "cli" }, "Capture Task", nil, { value_project = "Rex" })
      assert.equal(0, #f.prompts)
      assert.same(
        { "open", "obsidian://quickadd?vault=id9&choice=Capture%20Task&value-project=Rex" },
        opened(f)
      )
    end)

    it("needs a choice from the command line and never prompts there", function()
      local f = app({})
      local cli = { origin = "cli" }
      assert.has_error(function()
        qa_cmd.run(opts(), cli, {})
      end, qa_cmd.CLI)
      assert.has_error(function()
        qa_cmd.run(opts(), cli, { choice = "Capture Task" })
      end, "Pass value_project=... to run Capture Task from the command line.")
      qa_cmd.run(opts(), cli, { choice = "Capture Task", value_project = "Rex" })
      assert.equal(0, #f.prompts)
      assert.same(
        { "open", "obsidian://quickadd?vault=id9&choice=Capture%20Task&value-project=Rex" },
        opened(f)
      )
    end)

    it("runs a named choice for custom actions", function()
      local f = app({ "Rex" })
      qa_cmd.run_named(opts(), {}, "Capture Task")
      assert.same(
        { "open", "obsidian://quickadd?vault=id9&choice=Capture%20Task&value-project=Rex" },
        opened(f)
      )
      assert.has_error(function()
        qa_cmd.run_named(opts(), {}, "Nope")
      end, "QuickAdd choice 'Nope' not found")
    end)
  end)
end)
