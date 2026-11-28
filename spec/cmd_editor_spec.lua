-- luacheck: globals rex
local helper = require("spec.helper")
local config = require("rex-obsidian.lib.config")
local editor = require("rex-obsidian.lib.cmd.editor")

describe("editor.run", function()
  local home, file

  local function opts(given)
    return config.validate(given or {}, function() end)
  end

  local function fake(answers, env)
    env = env or {}
    env.HOME = home
    return helper.fake_rex({ env = env, uname = "Linux", answers = answers })
  end

  local function save_state(state)
    state.version = 1
    state.default = "a"
    state.vaults = { { name = "a", path = "/a" } }
    helper.write(file, helper.json.encode(state))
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

  it("saves the typed editor and keeps the vaults", function()
    save_state({ editor = { "vim" } })
    local f = fake({ "code  --wait" })
    assert.is_true(editor.run(opts(), {}, {}))
    assert.same({
      version = 1,
      default = "a",
      vaults = { { name = "a", path = "/a" } },
      editor = { "code", "--wait" },
    }, read_state())
    assert.equal("Obsidian: Set Editor", f.prompts[1].title)
    assert.equal("vim", f.prompts[1].value)
  end)

  it("clears the saved editor when the answer is empty", function()
    save_state({ editor = { "vim" } })
    fake({ "  " })
    assert.is_true(editor.run(opts(), {}, {}))
    assert.is_nil(read_state().editor)
  end)

  it("starts empty with no saved editor and names the fallback", function()
    save_state({})
    local f = fake({ "hx" }, { EDITOR = "nano" })
    assert.is_true(editor.run(opts(), {}, {}))
    assert.is_nil(f.prompts[1].value)
    assert.equal("Leave empty to use $VISUAL, $EDITOR, or vi (now: nano)", f.prompts[1].placeholder)
    assert.same({ "hx" }, read_state().editor)
  end)

  it("saves nothing when cancelled", function()
    save_state({ editor = { "vim" } })
    fake({ { nil, "cancelled" } })
    assert.is_nil(editor.run(opts(), {}, {}))
    assert.same({ "vim" }, read_state().editor)
  end)

  it("works before any vault is set up", function()
    fake({ "nvim" })
    assert.is_true(editor.run(opts(), {}, {}))
    assert.same({ "nvim" }, read_state().editor)
  end)

  it("takes editor= from the command line and never prompts there", function()
    save_state({})
    local f = fake({})
    local cli = { origin = "cli" }
    assert.has_error(function()
      editor.run(opts(), cli, {})
    end, "Set Editor needs editor=<command> when run from the command line.")
    assert.is_true(editor.run(opts(), cli, { editor = "nvim -p" }))
    assert.same({ "nvim", "-p" }, read_state().editor)
    assert.is_true(editor.run(opts(), cli, { editor = "" }))
    assert.is_nil(read_state().editor)
    assert.equal(0, #f.prompts)
  end)

  it("refuses when setup{} sets the editor", function()
    save_state({})
    fake({ "hx" })
    assert.has_error(function()
      editor.run(opts({ editor = { "nvim" } }), {}, {})
    end, "The editor is set in init.lua; edit setup{} there.")
  end)

  it("reports an unreadable state file", function()
    helper.write(file, "{ nope")
    fake({ "hx" })
    assert.has_error(function()
      editor.run(opts(), {}, {})
    end)
  end)
end)
