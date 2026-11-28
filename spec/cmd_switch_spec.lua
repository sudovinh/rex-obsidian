-- luacheck: globals rex
local helper = require("spec.helper")
local config = require("rex-obsidian.lib.config")
local switch = require("rex-obsidian.lib.cmd.switch")

describe("switch.run", function()
  local home, file

  local function opts(given)
    return config.validate(given or {}, function() end)
  end

  local function fake(answers)
    return helper.fake_rex({ env = { HOME = home }, uname = "Linux", answers = answers })
  end

  local function save_state(vaults)
    helper.write(
      file,
      helper.json.encode({ version = 1, default = vaults[1].name, vaults = vaults })
    )
  end

  before_each(function()
    home = helper.tmpdir()
    file = home .. "/.config/rex/rex-obsidian.json"
  end)
  after_each(function()
    helper.restore()
  end)

  it("says so when only one vault is set up", function()
    save_state({ { name = "a", path = "/a" } })
    fake({})
    assert.has_error(function()
      switch.run(opts(), {})
    end, "Only one vault is set up. Run Obsidian: Set Up… to add another.")
  end)

  it("saves the picked vault as the default", function()
    save_state({
      { name = "a", path = "/a" },
      { name = "b", path = "/b", daily = { format = "YYYY" } },
    })
    local f = fake({ "b" })
    switch.run(opts(), {})
    assert.same({
      version = 1,
      default = "b",
      vaults = {
        { name = "a", path = "/a" },
        { name = "b", path = "/b", daily = { format = "YYYY" } },
      },
    }, helper.json.decode(helper.read(file)))
    local items = f.prompts[1].items
    assert.equal("a", items[1].id)
    assert.equal("default", items[1].detail)
    assert.equal("/b", items[2].subtitle)
  end)

  it("writes nothing when cancelled", function()
    save_state({ { name = "a", path = "/a" }, { name = "b", path = "/b" } })
    local before = helper.read(file)
    fake({ { nil, "cancelled" } })
    switch.run(opts(), {})
    assert.equal(before, helper.read(file))
  end)

  it("points to init.lua when vaults come from setup{}", function()
    fake({})
    assert.has_error(function()
      switch.run(opts({ vaults = { { name = "a", path = "/a" } } }), {})
    end, "Vaults are set in init.lua; edit setup{} there.")
  end)

  it("saves a named vault from args without prompting", function()
    save_state({ { name = "a", path = "/a" }, { name = "b", path = "/b" } })
    local f = fake({})
    assert.is_true(switch.run(opts(), { origin = "cli" }, { vault = "b" }))
    assert.equal("b", helper.json.decode(helper.read(file)).default)
    assert.equal(0, #f.prompts)
  end)

  it("rejects an unknown vault name and writes nothing", function()
    save_state({ { name = "a", path = "/a" }, { name = "b", path = "/b" } })
    local before = helper.read(file)
    fake({})
    assert.has_error(function()
      switch.run(opts(), {}, { vault = "c" })
    end, "No saved vault named 'c'.")
    assert.equal(before, helper.read(file))
  end)

  it("fails from the command line without a vault arg", function()
    save_state({ { name = "a", path = "/a" }, { name = "b", path = "/b" } })
    local f = fake({})
    assert.has_error(function()
      switch.run(opts(), { origin = "cli" }, {})
    end, "Switch Vault needs vault=<name> when run from the command line.")
    assert.equal(0, #f.prompts)
  end)

  it("runs Set Up when no vault is saved", function()
    local f = fake({ { nil, "cancelled" } })
    assert.is_nil(switch.run(opts(), {}, {}))
    assert.equal("Obsidian: Set Up: Vault", f.prompts[1].title)
    assert.is_false(io.open(file, "rb") ~= nil)
  end)
end)
