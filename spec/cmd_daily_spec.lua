-- luacheck: globals rex
local helper = require("spec.helper")
local config = require("rex-obsidian.lib.config")
local dates = require("rex-obsidian.lib.dates")
local daily = require("rex-obsidian.lib.cmd.daily")

local NOW =
  os.date("*t", os.time({ year = 2026, month = 12, day = 2, hour = 12, min = 0, sec = 0 }))

local function exists(path)
  local f = io.open(path, "rb")
  if f then
    f:close()
  end
  return f ~= nil
end

describe("daily prev/next", function()
  local home, vault, real_now

  local function opts(daily_opts)
    return config.validate({
      vaults = { { name = "v", path = vault } },
      editor = { "$EDITOR" },
      daily = daily_opts or { folder = "Daily", format = "YYYY-MM-DD" },
    }, function() end)
  end

  -- label: the focused pane's label, or false for a block with none.
  local function fake(label)
    return helper.fake_rex({
      env = { HOME = home },
      uname = "Linux",
      session = {
        describe_block = function()
          if label == nil then
            return {}
          end
          return { block = { block_id = "block:2", label = label or "" } }
        end,
      },
    })
  end

  local function opened(f)
    for _, c in ipairs(f.calls) do
      if c.name == "new_layer" then
        return c.args.layout.options.command[5]
      end
    end
  end

  local function note(rel)
    helper.write(vault .. "/" .. rel, "x")
  end

  before_each(function()
    home = helper.tmpdir()
    vault = home .. "/vault"
    helper.write(vault .. "/.obsidian/app.json", "{}")
    real_now = dates.now
    dates.now = function()
      return NOW
    end
  end)
  after_each(function()
    dates.now = real_now
    helper.restore()
  end)

  it("steps back from today to the nearest note", function()
    note("Daily/2026-11-28.md")
    note("Daily/2026-11-30.md")
    local f = fake(nil)
    local res = daily.step(opts(), { block_id = "block:2" }, {}, -1)
    assert.same({ path = "Daily/2026-11-30.md" }, res)
    assert.equal(vault .. "/Daily/2026-11-30.md", opened(f))
  end)

  it("steps from the focused daily note", function()
    note("Daily/2026-11-28.md")
    note("Daily/2026-11-30.md")
    note("Daily/2026-12-01.md")
    fake("v: Daily/2026-11-30.md")
    local ctx = { block_id = "block:2" }
    assert.same({ path = "Daily/2026-11-28.md" }, daily.step(opts(), ctx, {}, -1))
    assert.same({ path = "Daily/2026-12-01.md" }, daily.step(opts(), ctx, {}, 1))
  end)

  it("starts from today when the label isn't a daily note", function()
    note("Daily/2026-11-30.md")
    note("Daily/2026-12-05.md")
    for _, label in ipairs({ "v: notes/x.md", false }) do
      fake(label)
      local res = daily.step(opts(), { block_id = "block:2" }, {}, 1)
      assert.same({ path = "Daily/2026-12-05.md" }, res)
    end
    fake(nil)
    assert.same({ path = "Daily/2026-11-30.md" }, daily.step(opts(), {}, {}, -1))
  end)

  it("ignores a daily note label from another vault", function()
    note("Daily/2026-11-28.md")
    note("Daily/2026-11-30.md")
    fake("other: Daily/2026-11-30.md")
    assert.same({ path = "Daily/2026-11-30.md" }, daily.step(opts(), { block_id = "b" }, {}, -1))
  end)

  it("keeps a far date= inside the window", function()
    note("Daily/2026-11-30.md")
    note("Daily/2028-06-01.md")
    fake(nil)
    local res = daily.step(opts(), { origin = "cli" }, { date = "3000-01-01" }, -1)
    assert.same({ path = "Daily/2026-11-30.md" }, res)
  end)

  it("date= sets the start", function()
    note("Daily/2026-11-28.md")
    note("Daily/2026-11-30.md")
    fake(nil)
    local res = daily.step(opts(), { origin = "cli" }, { date = "2026-11-29" }, -1)
    assert.same({ path = "Daily/2026-11-28.md" }, res)
    assert.has_error(function()
      daily.step(opts(), { origin = "cli" }, { date = "2026-13-01" }, -1)
    end, "Use date=YYYY-MM-DD")
    assert.has_error(function()
      daily.step(opts(), { origin = "cli" }, { date = "yesterday" }, -1)
    end, "Use date=YYYY-MM-DD")
  end)

  it("crosses folders in the format", function()
    local o = opts({ folder = "J", format = "YYYY/MM/YYYY-MM-DD" })
    note("J/2025/12/2025-12-31.md")
    note("J/2026/01/2026-01-02.md")
    fake("v: J/2026/01/2026-01-02.md")
    assert.same({ path = "J/2025/12/2025-12-31.md" }, daily.step(o, { block_id = "b" }, {}, -1))
    fake("v: J/2025/12/2025-12-31.md")
    assert.same({ path = "J/2026/01/2026-01-02.md" }, daily.step(o, { block_id = "b" }, {}, 1))
  end)

  it("skips the start's own note when the format has no day", function()
    local o = opts({ folder = "M", format = "YYYY-MM" })
    note("M/2026-11.md")
    note("M/2026-12.md")
    fake(nil)
    assert.same({ path = "M/2026-11.md" }, daily.step(o, {}, {}, -1))
    fake("v: M/2026-11.md")
    assert.same({ path = "M/2026-12.md" }, daily.step(o, { block_id = "b" }, {}, 1))
  end)

  it("says when there is none", function()
    note("Daily/2026-12-02.md")
    fake("v: Daily/2026-12-02.md")
    assert.has_error(function()
      daily.step(opts(), { block_id = "b" }, {}, -1)
    end, "No earlier daily note")
    assert.has_error(function()
      daily.step(opts(), { block_id = "b" }, {}, 1)
    end, "No later daily note")
  end)

  it("does not create today's note", function()
    note("Daily/2026-11-30.md")
    fake(nil)
    daily.step(opts(), {}, {}, -1)
    assert.is_false(exists(vault .. "/Daily/2026-12-02.md"))
  end)
end)
