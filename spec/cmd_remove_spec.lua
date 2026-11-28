-- luacheck: globals rex
local helper = require("spec.helper")
local config = require("rex-obsidian.lib.config")
local remove = require("rex-obsidian.lib.cmd.remove")

describe("remove.run", function()
  local home, file

  local function opts(given)
    return config.validate(given or {}, function() end)
  end

  local function fake(answers)
    return helper.fake_rex({ env = { HOME = home }, uname = "Linux", answers = answers })
  end

  local function save_state(default, vaults)
    helper.write(
      file,
      helper.json.encode({ version = 1, default = default, vaults = vaults, editor = { "vim" } })
    )
  end

  local function read_state()
    return helper.json.decode(helper.read(file))
  end

  before_each(function()
    home = helper.tmpdir()
    file = home .. "/.config/rex/rex-obsidian.json"
  end)
  after_each(function()
    helper.restore()
  end)

  it("removes the picked vault and keeps the rest", function()
    save_state("a", {
      { name = "a", path = "~/a" },
      { name = "b", path = "/b", daily = { folder = "J" } },
    })
    local f = fake({ "a" })
    assert.is_true(remove.run(opts(), {}, {}))
    assert.same({
      version = 1,
      default = "b",
      vaults = { { name = "b", path = "/b", daily = { folder = "J" } } },
      editor = { "vim" },
    }, read_state())
    local items = f.prompts[1].items
    assert.equal("Obsidian: Remove Vault", f.prompts[1].title)
    assert.equal(home .. "/a", items[1].subtitle)
    assert.equal("default", items[1].detail)
  end)

  it("keeps the default when another vault is removed", function()
    save_state("a", { { name = "a", path = "/a" }, { name = "b", path = "/b" } })
    fake({ "b" })
    remove.run(opts(), {}, {})
    assert.equal("a", read_state().default)
  end)

  it("removes the last vault, so the next action starts Set Up", function()
    save_state("a", { { name = "a", path = "/a" } })
    fake({ "a" })
    assert.is_true(remove.run(opts(), {}, {}))
    local s = read_state()
    assert.is_nil(s.default)
    assert.same({}, s.vaults)
    assert.same({ "vim" }, s.editor)
  end)

  it("saves nothing when cancelled", function()
    save_state("a", { { name = "a", path = "/a" } })
    fake({ { nil, "cancelled" } })
    assert.is_nil(remove.run(opts(), {}, {}))
    assert.equal(1, #read_state().vaults)
  end)

  it("takes vault= from the command line and never prompts there", function()
    save_state("a", { { name = "a", path = "/a" }, { name = "b", path = "/b" } })
    local f = fake({})
    local cli = { origin = "cli" }
    assert.has_error(function()
      remove.run(opts(), cli, {})
    end, "Remove Vault needs vault=<name> when run from the command line.")
    assert.has_error(function()
      remove.run(opts(), cli, { vault = "zzz" })
    end, "No saved vault named 'zzz'.")
    assert.is_true(remove.run(opts(), cli, { vault = "b" }))
    assert.equal(1, #read_state().vaults)
    assert.equal(0, #f.prompts)
  end)

  it("says so when no vault is saved", function()
    fake({})
    assert.has_error(function()
      remove.run(opts(), {}, {})
    end, "No vaults are saved.")
  end)

  it("refuses when setup{} sets the vaults", function()
    save_state("a", { { name = "a", path = "/a" } })
    fake({ "a" })
    assert.has_error(function()
      remove.run(opts({ vaults = { { name = "x", path = "/x" } } }), {}, {})
    end, "Vaults are set in init.lua; edit setup{} there.")
  end)
end)
