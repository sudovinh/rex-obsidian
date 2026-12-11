-- luacheck: globals rex
local helper = require("spec.helper")
local config = require("rex-obsidian.lib.config")
local runtime = require("rex-obsidian.lib.runtime")
local ui = require("rex-obsidian.lib.ui")

local p = io.popen("pwd")
local FIXTURE = p:read("*l") .. "/spec/fixtures/vault"
p:close()

local function opts(given)
  return config.validate(given or {}, function() end)
end

local function write_state(home, state)
  helper.write(home .. "/.config/rex/rex-obsidian.json", helper.json.encode(state))
end

describe("runtime.load", function()
  local home
  before_each(function()
    home = helper.tmpdir()
  end)
  after_each(function()
    helper.restore()
  end)

  it("reports no vault when nothing is configured", function()
    helper.fake_rex({ env = { HOME = home }, uname = "Linux" })
    local run, err = runtime.load(opts(), nil)
    assert.is_nil(run)
    assert.equal("no vault configured", err)
  end)

  it("reports no editor when vaults are saved without one", function()
    helper.fake_rex({ env = { HOME = home }, uname = "Linux" })
    write_state(home, { version = 1, default = "v", vaults = { { name = "v", path = FIXTURE } } })
    local run, err = runtime.load(opts(), nil)
    assert.is_nil(run)
    assert.equal(runtime.NO_EDITOR, err)
  end)

  it("reports an unreadable state file instead of no vault", function()
    helper.fake_rex({ env = { HOME = home }, uname = "Linux" })
    local file = home .. "/.config/rex/rex-obsidian.json"
    helper.write(file, "{nope")
    assert.same(
      { nil, "Could not read " .. file .. ": it is not a JSON object. Fix or remove it." },
      { runtime.load(opts(), nil) }
    )
    write_state(home, { version = 99, vaults = {} })
    assert.same(
      { nil, "Could not read " .. file .. ": it is from a newer version (99). Fix or remove it." },
      { runtime.load(opts(), nil) }
    )
  end)

  it("treats a missing state file as no vault", function()
    helper.fake_rex({ env = { HOME = home }, uname = "Linux" })
    local state, err = runtime.read_state({ HOME = home })
    assert.is_nil(err)
    assert.same({ version = 1, vaults = {} }, state)
  end)

  it("reports a vault folder missing on this machine", function()
    helper.fake_rex({ env = { HOME = home }, uname = "Linux" })
    write_state(home, { version = 1, default = "x", vaults = { { name = "x", path = "/nope" } } })
    local run, err = runtime.load(opts(), nil)
    assert.is_nil(run)
    assert.equal("Vault not found at /nope on this machine", err)
  end)

  it("resolves settings from the fixture vault", function()
    local fake = helper.fake_rex({ env = { HOME = home }, uname = "Darwin" })
    write_state(home, {
      version = 1,
      default = "v",
      vaults = { { name = "v", path = FIXTURE } },
      editor = { "vi" },
    })
    helper.write(
      home .. "/Library/Application Support/obsidian/obsidian.json",
      helper.json.encode({ vaults = { abc = { path = FIXTURE } } })
    )
    local run = assert(runtime.load(opts(), nil))
    assert.equal("assets/templates", run.settings.templates_folder)
    assert.same({ name = "v", path = FIXTURE, id = "abc" }, run.vault)
    assert.equal("Darwin", run.os_name)
    assert.equal(home, run.env.HOME)
    assert.is_table(run.now)
    local envs = 0
    for _, argv in ipairs(fake.execs) do
      if argv[1] == "env" then
        envs = envs + 1
      end
    end
    assert.equal(1, envs)
  end)

  it("applies a vault's saved daily settings to that vault only", function()
    helper.fake_rex({ env = { HOME = home }, uname = "Linux" })
    local b = home .. "/b"
    helper.write(
      b .. "/.obsidian/core-plugins.json",
      helper.json.encode({ ["daily-notes"] = true })
    )
    helper.write(b .. "/.obsidian/daily-notes.json", helper.json.encode({ folder = "Days" }))
    write_state(home, {
      version = 1,
      default = "a",
      editor = { "vi" },
      vaults = {
        { name = "a", path = FIXTURE, daily = { folder = "Journal", format = "YYYY" } },
        { name = "b", path = b },
      },
    })
    local run = assert(runtime.load(opts(), nil))
    assert.equal("Journal", run.settings.daily.folder)
    assert.equal("YYYY", run.settings.daily.format)
    run = assert(runtime.load(opts(), "b"))
    assert.equal("core", run.settings.daily.source)
    assert.equal("Days", run.settings.daily.folder)
    run = assert(runtime.load(opts({ daily = { folder = "Setup" } }), "a"))
    assert.equal("Setup", run.settings.daily.folder)
    assert.equal("YYYY-MM-DD", run.settings.daily.format)
  end)

  it("expands ~ in setup vault paths", function()
    helper.fake_rex({ env = { HOME = home }, uname = "Linux" })
    os.execute("mkdir -p '" .. home .. "/notes'")
    local run = assert(
      runtime.load(opts({ vaults = { { name = "n", path = "~/notes" } }, editor = { "vi" } }), nil)
    )
    assert.equal(home .. "/notes", run.vault.path)
  end)
end)

describe("runtime.ensure", function()
  local home
  before_each(function()
    home = helper.tmpdir()
  end)
  after_each(function()
    helper.restore()
  end)

  it("returns nil when onboarding is cancelled", function()
    helper.fake_rex({ env = { HOME = home }, uname = "Linux", answers = { { nil, "cancelled" } } })
    assert.is_nil(runtime.ensure(opts(), {}, nil))
  end)

  it("logs an unreadable state file with the plugin prefix", function()
    local f = helper.fake_rex({ env = { HOME = home }, uname = "Linux" })
    write_state(home, { version = 99, vaults = {} })
    local _, err = runtime.read_state({ HOME = home })
    assert.is_string(err)
    assert.equal("rex-obsidian: ignoring ", f.logs[#f.logs].msg:sub(1, 23))
  end)

  it("raises other load errors", function()
    helper.fake_rex({ env = { HOME = home }, uname = "Linux" })
    write_state(home, { version = 1, vaults = { { name = "x", path = "/nope" } } })
    assert.has_error(function()
      runtime.ensure(opts(), {}, nil)
    end, "Vault not found at /nope on this machine")
  end)
end)

describe("ui prompts", function()
  after_each(function()
    helper.restore()
  end)

  it("returns the answer", function()
    helper.fake_rex({ answers = { "hi" } })
    assert.equal("hi", ui.input({ title = "T" }))
  end)

  it("returns nil on cancel and timeout", function()
    helper.fake_rex({ answers = { { nil, "cancelled" }, { nil, "timeout" } } })
    assert.is_nil(ui.input({ title = "T" }))
    assert.is_nil(ui.pick({ title = "T", items = {} }))
  end)

  it("raises on other reasons", function()
    for _, why in ipairs({ "no_client", "unsupported", "busy", "failed" }) do
      helper.fake_rex({ answers = { { nil, why } } })
      assert.has_error(function()
        ui.pick({ title = "Obsidian: Find", items = {} })
      end, "Obsidian: Find: " .. why)
    end
  end)
end)

describe("ui.open", function()
  local fake
  after_each(function()
    helper.restore()
  end)

  local function run_with(given)
    local o = opts(given)
    return { opts = o, eff = config.effective(o, nil), vault = { name = "v", path = "/v" } }
  end

  it("opens a float with the default editor command", function()
    fake = helper.fake_rex({ session = { new_layer = { block_ids = { "block:9" } } } })
    ui.open(run_with({}), "Note.md", { block_id = "block:2" })
    assert.equal("new_layer", fake.calls[1].name)
    local args = fake.calls[1].args
    assert.same({ 0.1, 0.1, 0.8, 0.8 }, args.bounds)
    assert.is_true(args.focus)
    assert.equal("com.superlogical.terminal.shell", args.layout.flavor)
    assert.same({
      command = { "sh", "-c", 'exec ${VISUAL:-${EDITOR:-vi}} "$1"', "_", "/v/Note.md" },
      cwd = "/v",
      interactive = true,
    }, args.layout.options)
    assert.same({ name = "focus_block", args = { block_id = "block:9" } }, fake.calls[2])
  end)

  it("uses the shell fallback for the $EDITOR marker", function()
    fake = helper.fake_rex()
    ui.open(run_with({ editor = { "$EDITOR" } }), "Note.md", {})
    assert.same({
      command = { "sh", "-c", 'exec ${VISUAL:-${EDITOR:-vi}} "$1"', "_", "/v/Note.md" },
      cwd = "/v",
      interactive = true,
    }, fake.calls[1].args.layout.options)
  end)

  it("passes the line to $EDITOR only for editors that take +LINE", function()
    fake = helper.fake_rex()
    ui.open(run_with({ editor = { "$EDITOR" } }), "Note.md", {}, 7)
    local cmd = fake.calls[1].args.layout.options.command
    assert.same({ "_", "/v/Note.md", "7" }, { cmd[4], cmd[5], cmd[6] })
    -- Run the script with stand-in editors that print their arguments.
    local dir = helper.tmpdir()
    for _, name in ipairs({ "nvim", "hx" }) do
      helper.write(dir .. "/" .. name, '#!/bin/sh\necho "$@"\n')
      os.execute("chmod +x '" .. dir .. "/" .. name .. "'")
    end
    local function run(editor)
      local q = "'" .. cmd[3]:gsub("'", "'\\''") .. "'"
      local h =
        io.popen("EDITOR='" .. dir .. "/" .. editor .. "' VISUAL= sh -c " .. q .. " _ f.md 7")
      local out = h:read("*l")
      h:close()
      return out
    end
    assert.equal("+7 f.md", run("nvim"))
    assert.equal("+7 f.md", run("nvim -u NONE"):gsub("^%-u NONE ", ""))
    assert.equal("f.md", run("hx"))
    assert.equal("-- f.md", run("nvim --"))
  end)

  it("uses the configured editor", function()
    fake = helper.fake_rex()
    ui.open(run_with({ editor = { "nvim" } }), "Note.md", {})
    local options = fake.calls[1].args.layout.options
    assert.same({ "nvim", "/v/Note.md" }, options.command)
    assert.is_nil(options.interactive)
  end)

  it("splits right of the focused block", function()
    fake = helper.fake_rex()
    ui.open(run_with({ open_in = "split" }), "a/B.md", { block_id = "block:2" })
    local args = fake.calls[1].args
    assert.equal("new_split", fake.calls[1].name)
    assert.equal("block:2", args.anchor_id)
    assert.equal("horizontal", args.direction)
    assert.equal("after", args.side)
    assert.is_true(args.focus)
    assert.equal("focus_block", fake.calls[2].name)
  end)

  it("raises when the pane can't be opened", function()
    fake = helper.fake_rex({
      session = {
        new_layer = function()
          return nil, "no window"
        end,
      },
    })
    assert.has_error(function()
      ui.open(run_with({}), "a/Note.md", {})
    end, "Could not open Note.md: no window")
    assert.equal(1, #fake.calls)
  end)

  it("opens a tab", function()
    fake = helper.fake_rex()
    ui.open(run_with({ open_in = "tab" }), "Note.md", {})
    assert.equal("new_window", fake.calls[1].name)
    assert.is_table(fake.calls[1].args.layout)
    assert.same({ block_id = "block:1" }, fake.calls[2].args)
  end)

  it("labels the opened pane with the note path", function()
    fake = helper.fake_rex({ session = { new_layer = { block_ids = { "block:9" } } } })
    local id = ui.open(run_with({}), "Daily/2026-12-01.md", {})
    assert.equal("block:9", id)
    assert.same({
      name = "set_block_label",
      args = { block_id = "block:9", label = "v: Daily/2026-12-01.md" },
    }, fake.calls[3])
  end)

  it("trims long labels from the left", function()
    local rel = string.rep("é", 150) .. ".md"
    local label = ui.label("v", rel)
    local chars = select(2, label:gsub("[^\128-\191]", ""))
    assert.equal(128, chars)
    assert.equal("…", label:sub(1, 3))
    assert.equal(rel:sub(-#label + 3), label:sub(4))
    assert.equal("v: a/b.md", ui.label("v", "a/b.md"))
  end)

  it("a failed label only logs", function()
    fake = helper.fake_rex({
      session = {
        set_block_label = function()
          return nil, "boom"
        end,
      },
    })
    ui.open(run_with({}), "a.md", {})
    assert.equal("focus_block", fake.calls[2].name)
    assert.equal("warn", fake.logs[#fake.logs].level)
    assert.matches("boom", fake.logs[#fake.logs].msg)
  end)
end)
