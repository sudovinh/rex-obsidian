-- luacheck: globals rex
local helper = require("spec.helper")
local config = require("rex-obsidian.lib.config")
local setup = require("rex-obsidian.lib.cmd.setup")

local p = io.popen("pwd")
local FIXTURE = p:read("*l") .. "/spec/fixtures/vault"
p:close()

local function opts(given)
  return config.validate(given or {}, function() end)
end

local function state_file(home)
  return home .. "/.config/rex/rex-obsidian.json"
end

local function read_state(home)
  return helper.json.decode(helper.read(state_file(home)))
end

local function exists(path)
  local f = io.open(path, "rb")
  if f then
    f:close()
  end
  return f ~= nil
end

-- A copy of the fixture vault whose daily settings come from Periodic Notes.
local function vault_with_daily(dir)
  local path = dir .. "/vault"
  assert(os.execute("cp -R '" .. FIXTURE .. "' '" .. path .. "'") == 0)
  helper.write(
    path .. "/.obsidian/plugins/periodic-notes/data.json",
    helper.json.encode({ daily = { enabled = true, folder = "plan/daily", format = "YYYY-MM-DD" } })
  )
  return path
end

describe("setup.run", function()
  local home
  before_each(function()
    home = helper.tmpdir()
  end)
  after_each(function()
    helper.restore()
  end)

  local function fake(answers, env, shell_editor)
    env = env or {}
    env.HOME = home
    return helper.fake_rex({
      env = env,
      uname = "Linux",
      answers = answers,
      shell_editor = shell_editor,
    })
  end

  it("saves the picked vault as default with the editor", function()
    local vault = vault_with_daily(home)
    local f = fake({ vault, "type", "nvim", "save" })
    assert.is_true(setup.run(opts(), {}))
    assert.same({
      version = 1,
      default = "vault",
      vaults = { { name = "vault", path = "~/vault" } },
      editor = { "nvim" },
    }, read_state(home))
    assert.equal(4, #f.prompts)
  end)

  it("splits a typed editor on spaces", function()
    local vault = vault_with_daily(home)
    fake({ vault, "type", "code  -w", "use", "save" })
    assert.is_true(setup.run(opts(), {}))
    assert.same({ "code", "-w" }, read_state(home).editor)
  end)

  it("fills in the saved editor when run again", function()
    local vault = vault_with_daily(home)
    helper.write(state_file(home), helper.json.encode({ version = 1, editor = { "code", "-w" } }))
    local f = fake({ vault, "type", "code -w", "use", "save" }, { EDITOR = "nano" })
    assert.is_true(setup.run(opts(), {}))
    assert.equal("code -w", f.prompts[3].value)
    assert.same({ "code", "-w" }, read_state(home).editor)
  end)

  it("writes nothing when a step is cancelled", function()
    local vault = vault_with_daily(home)
    fake({ vault, { nil, "cancelled" } })
    assert.is_nil(setup.run(opts(), {}))
    assert.is_false(exists(state_file(home)))
  end)

  it("writes nothing when the summary is cancelled", function()
    fake({ FIXTURE, "type", "nvim", "defaults", { nil, "cancelled" } })
    assert.is_nil(setup.run(opts(), {}))
    assert.is_false(exists(state_file(home)))
  end)

  it("keeps vaults already saved", function()
    local vault = vault_with_daily(home)
    helper.write(
      state_file(home),
      helper.json.encode({ version = 1, default = "a", vaults = { { name = "a", path = "/a" } } })
    )
    fake({ vault, "type", "nvim", "save" })
    assert.is_true(setup.run(opts(), {}))
    local s = read_state(home)
    assert.same({ { name = "a", path = "/a" }, { name = "vault", path = "~/vault" } }, s.vaults)
    assert.equal("vault", s.default)
  end)

  it("lists discovered vaults and marks saved ones", function()
    local vault = vault_with_daily(home)
    helper.write(
      home .. "/.config/obsidian/obsidian.json",
      helper.json.encode({ vaults = { id1 = { path = vault }, id2 = { path = "/other/b" } } })
    )
    helper.write(
      state_file(home),
      helper.json.encode({ version = 1, vaults = { { name = "vault", path = vault } } })
    )
    local f = fake({ { nil, "cancelled" } })
    assert.is_nil(setup.run(opts(), {}))
    local pick = f.prompts[1]
    assert.is_true(pick.allow_other)
    local by_id = {}
    for _, item in ipairs(pick.items) do
      by_id[item.id] = item
    end
    assert.equal("saved", by_id[vault].detail)
    assert.equal("b", by_id["/other/b"].title)
    assert.is_nil(by_id["/other/b"].detail)
    assert.equal(2, #pick.items)
  end)

  it("accepts a typed path with ~", function()
    vault_with_daily(home)
    fake({ { text = " ~/vault " }, "type", "nvim", "save" })
    assert.is_true(setup.run(opts(), {}))
    assert.equal("~/vault", read_state(home).vaults[1].path)
  end)

  it("raises when the folder does not exist", function()
    fake({ { text = "/nope" } })
    assert.has_error(function()
      setup.run(opts(), {})
    end, "No folder at /nope")
  end)

  it("asks before using a folder without .obsidian", function()
    local dir = home .. "/plain"
    os.execute("mkdir -p '" .. dir .. "'")
    local f = fake({ dir, "use", "type", "nvim", "defaults", "save" })
    assert.is_true(setup.run(opts(), {}))
    assert.equal("Obsidian: Set Up: Not an Obsidian vault", f.prompts[2].title)
    assert.same({ "use", "back" }, { f.prompts[2].items[1].id, f.prompts[2].items[2].id })
    assert.equal("Use it anyway", f.prompts[2].items[1].title)
    assert.equal(dir, f.prompts[2].items[1].subtitle)
    assert.equal("Pick another folder", f.prompts[2].items[2].title)
    for _, l in ipairs(f.logs) do
      assert.not_equal("warn", l.level)
    end
    assert.equal("~/plain", read_state(home).vaults[1].path)
  end)

  it("picks another folder after going back", function()
    local dir = home .. "/plain"
    local vault = vault_with_daily(home)
    os.execute("mkdir -p '" .. dir .. "'")
    fake({ dir, "back", vault, "type", "nvim", "save" })
    assert.is_true(setup.run(opts(), {}))
    assert.equal("~/vault", read_state(home).vaults[1].path)
  end)

  it("skips the editor question when init.lua sets one", function()
    local f = fake({ FIXTURE, "defaults", "save" })
    assert.is_true(setup.run(opts({ editor = { "hx" } }), {}))
    assert.equal("hx", f.prompts[3].items[2].detail)
    assert.is_nil(read_state(home).editor)
  end)

  it("shows the editor in the summary", function()
    local f = fake({ FIXTURE, "env", "defaults", "save" }, nil, "vim")
    assert.is_true(setup.run(opts(), {}))
    local item = f.prompts[4].items[2]
    assert.equal("editor", item.id)
    assert.equal("Editor", item.title)
    assert.equal("document", item.icon)
    assert.equal("$EDITOR (vim)", item.detail)
    assert.same({ "$EDITOR" }, read_state(home).editor)
  end)

  it("offers daily options when the vault has no daily settings", function()
    local f = fake({ FIXTURE, "type", "nvim", "custom", "Journal/", "YYYY/MM-DD", "save" })
    assert.is_true(setup.run(opts(), {}))
    local titles = {}
    for _, item in ipairs(f.prompts[4].items) do
      titles[#titles + 1] = item.title
    end
    assert.same({
      "Use defaults (vault root, YYYY-MM-DD)",
      "Set folder and format…",
      "Run a QuickAdd choice",
    }, titles)
    local s = read_state(home)
    assert.is_nil(s.daily)
    assert.same({ folder = "Journal", format = "YYYY/MM-DD" }, s.vaults[1].daily)
  end)

  it("stores a QuickAdd choice for Today", function()
    local f = fake({ FIXTURE, "type", "nvim", "quickadd", "Open Daily", "save" })
    assert.is_true(setup.run(opts(), {}))
    assert.same({ quickadd = "Open Daily" }, read_state(home).vaults[1].daily)
    local ids = {}
    for _, item in ipairs(f.prompts[5].items) do
      ids[item.id] = true
    end
    assert.is_true(ids["Open Daily"])
    assert.is_nil(ids["New Note"])
  end)

  it("hides the QuickAdd option when QuickAdd is turned off", function()
    local f = fake({ FIXTURE, "type", "nvim", "defaults", "save" })
    assert.is_true(setup.run(opts({ quickadd = false }), {}))
    assert.equal(2, #f.prompts[4].items)
    assert.is_nil(read_state(home).vaults[1].daily)
  end)

  it("shows a summary before saving", function()
    local f = fake({ FIXTURE, "type", "nvim", "defaults", "save" })
    assert.is_true(setup.run(opts(), {}))
    local details = {}
    for _, item in ipairs(f.prompts[5].items) do
      details[item.id] = item.detail
    end
    assert.equal("vault root, YYYY-MM-DD", details.daily)
    assert.equal("assets/templates", details.templates)
    assert.equal("Templater on", details.templater)
    assert.is_truthy(details.quickadd:match("^%d+ choices$"))
  end)

  it("refuses to overwrite a state file it can't read", function()
    local why = {
      ["{nope"] = "it is not a JSON object",
      ['{"version":2}'] = "it is from a newer version (2)",
    }
    for _, text in ipairs({ "{nope", '{"version":2}' }) do
      helper.write(state_file(home), text)
      local f = fake({ FIXTURE, "type", "nvim", "defaults", "save" })
      assert.has_error(function()
        setup.run(opts(), {})
      end, "Could not read " .. state_file(home) .. ": " .. why[text] .. ". Fix or remove it.")
      assert.equal(0, #f.prompts)
      assert.equal(text, helper.read(state_file(home)))
    end
  end)

  it("saves daily settings on the picked vault only", function()
    helper.write(
      state_file(home),
      helper.json.encode({
        version = 1,
        default = "a",
        vaults = { { name = "a", path = "/a", daily = { folder = "A" } } },
      })
    )
    fake({ FIXTURE, "type", "nvim", "custom", "B", "YYYY", "save" })
    assert.is_true(setup.run(opts(), {}))
    local s = read_state(home)
    assert.same({ folder = "A" }, s.vaults[1].daily)
    assert.same({ folder = "B", format = "YYYY" }, s.vaults[2].daily)
  end)

  it("drops saved daily settings when the vault now has its own", function()
    local vault = vault_with_daily(home)
    helper.write(
      state_file(home),
      helper.json.encode({
        version = 1,
        vaults = { { name = "vault", path = vault, daily = { folder = "Old" } } },
      })
    )
    fake({ vault, "type", "nvim", "save" })
    assert.is_true(setup.run(opts(), {}))
    assert.is_nil(read_state(home).vaults[1].daily)
  end)

  it("fails instead of prompting from the command line", function()
    local f = fake({ "/x" })
    for _, origin in ipairs({ "cli", "api" }) do
      assert.has_error(function()
        setup.run(opts(), { origin = origin })
      end, "Set Up needs a Rex app; run it from the palette.")
    end
    assert.equal(0, #f.prompts)
  end)

  it("refuses when vaults come from init.lua", function()
    fake({})
    assert.has_error(function()
      setup.run(opts({ vaults = { { name = "a", path = "/a" } } }), {})
    end, "Vaults are set in init.lua; edit setup{} there.")
  end)
end)

describe("runtime.ensure with onboarding", function()
  local home
  before_each(function()
    home = helper.tmpdir()
  end)
  after_each(function()
    helper.restore()
  end)

  it("onboards then loads the vault", function()
    local runtime = require("rex-obsidian.lib.runtime")
    local vault = vault_with_daily(home)
    local f = helper.fake_rex({
      env = { HOME = home },
      uname = "Linux",
      answers = { vault, "type", "nvim", "save" },
    })
    local run = assert(runtime.ensure(opts(), {}, nil))
    assert.equal(vault, run.vault.path)
    assert.same({ "nvim" }, run.eff.editor)
    local envs = 0
    for _, argv in ipairs(f.execs) do
      if argv[1] == "env" then
        envs = envs + 1
      end
    end
    assert.equal(1, envs)
  end)

  it("runs Set Up when the saved file has no editor", function()
    local runtime = require("rex-obsidian.lib.runtime")
    local vault = vault_with_daily(home)
    helper.write(
      state_file(home),
      helper.json.encode({
        version = 1,
        default = "vault",
        vaults = { { name = "vault", path = vault } },
      })
    )
    helper.fake_rex({
      env = { HOME = home },
      uname = "Linux",
      answers = { vault, "type", "nvim", "save" },
    })
    local run = assert(runtime.ensure(opts(), {}, nil))
    assert.same({ "nvim" }, run.eff.editor)
  end)

  it("asks only for the editor when vaults come from init.lua", function()
    local runtime = require("rex-obsidian.lib.runtime")
    local vault = vault_with_daily(home)
    local f = helper.fake_rex({
      env = { HOME = home },
      uname = "Linux",
      answers = { "type", "nvim" },
    })
    local run = assert(runtime.ensure(opts({ vaults = { { name = "v", path = vault } } }), {}, nil))
    assert.same({ "nvim" }, run.eff.editor)
    assert.equal("Obsidian: Set Editor", f.prompts[1].title)
  end)

  it("fails from the command line without an editor", function()
    local runtime = require("rex-obsidian.lib.runtime")
    local vault = vault_with_daily(home)
    local f = helper.fake_rex({ env = { HOME = home }, uname = "Linux" })
    local cli = { origin = "cli" }
    assert.has_error(function()
      runtime.ensure(opts({ vaults = { { name = "v", path = vault } } }), cli, nil)
    end, "No editor is set. Run Obsidian: Set Editor.")
    helper.write(
      state_file(home),
      helper.json.encode({
        version = 1,
        default = "vault",
        vaults = { { name = "vault", path = vault } },
      })
    )
    assert.has_error(function()
      runtime.ensure(opts(), cli, nil)
    end, "No editor is set. Run Obsidian: Set Up.")
    assert.equal(0, #f.prompts)
  end)

  it("returns nil when the editor question is cancelled", function()
    local runtime = require("rex-obsidian.lib.runtime")
    local vault = vault_with_daily(home)
    helper.fake_rex({ env = { HOME = home }, uname = "Linux", answers = { { nil, "cancelled" } } })
    assert.is_nil(runtime.ensure(opts({ vaults = { { name = "v", path = vault } } }), {}, nil))
  end)
end)
