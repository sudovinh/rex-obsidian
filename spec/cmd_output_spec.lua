-- luacheck: globals rex
local helper = require("spec.helper")
local config = require("rex-obsidian.lib.config")
local dates = require("rex-obsidian.lib.dates")
local output = require("rex-obsidian.lib.cmd.output")

local NOW =
  os.date("*t", os.time({ year = 2026, month = 11, day = 27, hour = 14, min = 5, sec = 0 }))

local TERMINAL = "com.superlogical.terminal"

local function exists(path)
  local f = io.open(path, "rb")
  if f then
    f:close()
  end
  return f ~= nil
end

local function numbered(from, to)
  local lines = {}
  for i = from, to do
    lines[#lines + 1] = "line " .. i
  end
  return table.concat(lines, "\n")
end

local function terminal(id)
  return { block = { block_id = id, creator_name = TERMINAL } }
end

describe("output.run", function()
  local home, vault, real_now

  local function opts(given)
    given = given or {}
    given.vaults = { { name = "v", path = vault } }
    given.editor = { "vi" }
    return config.validate(given, function() end)
  end

  -- extra: block (methods) and session (methods) for the fake.
  local function fake(answers, extra)
    extra = extra or {}
    local block = extra.block
      or {
        format = { content = numbered(1, 300) .. "\n\n" },
        pwd = { pwd = "file:///tmp/x" },
      }
    local session = extra.session
      or {
        describe_block = function(args)
          return terminal(args.block_id)
        end,
      }
    return helper.fake_rex({
      env = { HOME = home },
      uname = "Linux",
      answers = answers,
      block = block,
      session = session,
    })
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

  it("saves the last lines and the directory as a note without opening it", function()
    local f = fake({ "Build log" })
    output.run(opts(), { block_id = "block:7" }, {})
    local text = helper.read(vault .. "/Build log.md")
    assert.equal("Directory: /tmp/x\n\n```\n" .. numbered(101, 300) .. "\n```\n", text)
    assert.equal("Output 2026-11-27 1405", f.prompts[1].value)
    assert.same({
      block_id = "block:7",
      format = "text",
      trim = true,
      unwrap = true,
      max_bytes = 900000,
    }, f.block_calls[1].args)
    assert.equal(TERMINAL, f.block_calls[1].creator)
    for _, c in ipairs(f.calls) do
      assert.not_equal("new_layer", c.name)
    end
  end)

  it("falls back to the active window's focused block", function()
    local f = fake({ "Log" }, {
      session = {
        describe_block = function(args)
          if args.block_id == "block:2" then
            return terminal("block:2")
          end
          return { block = { block_id = args.block_id, creator_name = "com.example.web" } }
        end,
        view = {
          active_window_id = "window:2",
          windows = {
            { window_id = "window:1", focused_block_id = "block:1" },
            { window_id = "window:2", focused_block_id = "block:2" },
          },
        },
      },
    })
    output.run(opts(), { block_id = "block:9" }, {})
    assert.equal("block:2", f.block_calls[1].args.block_id)
    assert.is_true(exists(vault .. "/Log.md"))
  end)

  it("fails when there is no terminal", function()
    fake({ "Log" }, {
      session = {
        describe_block = { block = { creator_name = "com.example.web" } },
        view = {
          active_window_id = "w",
          windows = { { window_id = "w", focused_block_id = "x" } },
        },
      },
    })
    assert.has_error(function()
      output.run(opts(), { block_id = "b" }, {})
    end, "No terminal pane to save output from.")
  end)

  it("creates nothing when the title is cancelled", function()
    fake({ { nil, "cancelled" } })
    output.run(opts(), { block_id = "block:7" }, {})
    assert.is_false(exists(vault .. "/Output 2026-11-27 1405.md"))
  end)

  it("reads the rest of long output and keeps the tail", function()
    local first = numbered(1, 150) .. "\n"
    local rest = numbered(151, 300) .. "\n"
    local reads = {}
    fake({ "Logs", "Long" }, {
      block = {
        format = { content = first, id = 4, total = #first + #rest, eof = false },
        blob_read = function(args)
          reads[#reads + 1] = args
          local data = rest:sub(args.offset - #first + 1, args.offset - #first + 400)
          return {
            id = 4,
            data = data,
            total = #first + #rest,
            eof = args.offset + #data >= #first + #rest,
          }
        end,
        process = { foreground = { pid = 2, user_id = 1, name = "make", cwd = "/srv/app" } },
      },
    })
    output.run(opts({ save_output = { lines = 3, folder = "Logs" } }), { block_id = "block:7" }, {})
    assert.equal(
      "Directory: /srv/app\n\n```\nline 298\nline 299\nline 300\n```\n",
      helper.read(vault .. "/Logs/Long.md")
    )
    assert.equal(#first, reads[1].offset)
    assert.equal(4, reads[1].id)
    assert.is_true(#reads > 1)
  end)

  it("decodes a pwd URL with a host and omits an unknown directory", function()
    fake({ "A" }, {
      block = { format = { content = "x" }, pwd = { pwd = "file://mac.local/tmp/a%20b" } },
    })
    output.run(opts(), { block_id = "block:7" }, {})
    assert.equal("Directory: /tmp/a b\n\n```\nx\n```\n", helper.read(vault .. "/A.md"))
    fake({ "B" }, { block = { format = { content = "y" }, pwd = {}, process = {} } })
    output.run(opts(), { block_id = "block:7" }, {})
    assert.equal("```\ny\n```\n", helper.read(vault .. "/B.md"))
  end)

  it("takes the title from args and fails without one from the command line", function()
    local f = fake({})
    output.run(opts(), { block_id = "block:7", origin = "cli" }, { title = "Args" })
    assert.is_true(exists(vault .. "/Args.md"))
    assert.equal(0, #f.prompts)
    fake({})
    assert.has_error(function()
      output.run(opts(), { block_id = "block:7", origin = "cli" }, {})
    end, "Pass title=... to save pane output from the command line.")
  end)

  describe("folder", function()
    before_each(function()
      os.execute("mkdir -p '" .. vault .. "/Logs' '" .. vault .. "/Other'")
    end)

    it("asks for a folder, defaulting to save_output.folder", function()
      local f = fake({ "Other", "Log" })
      output.run(opts({ save_output = { folder = "Logs" } }), { block_id = "block:7" }, {})
      assert.equal("Obsidian: Save Pane Output: Folder", f.prompts[1].title)
      assert.equal("Logs", f.prompts[1].items[1].id)
      assert.equal("default", f.prompts[1].items[1].detail)
      assert.is_true(exists(vault .. "/Other/Log.md"))
    end)

    it("defaults to the new-note folder without save_output.folder", function()
      helper.write(
        vault .. "/.obsidian/app.json",
        helper.json.encode({ newFileLocation = "folder", newFileFolderPath = "Other" })
      )
      local f = fake({ "Other", "Log" })
      output.run(opts(), { block_id = "block:7" }, {})
      assert.equal("Other", f.prompts[1].items[1].id)
    end)

    it("folder= skips the question", function()
      local f = fake({ "Log" })
      output.run(opts(), { block_id = "block:7" }, { folder = "Logs" })
      assert.equal(1, #f.prompts)
      assert.is_true(exists(vault .. "/Logs/Log.md"))
    end)

    it("saves nothing when the folder question is cancelled", function()
      local f = fake({ { nil, "cancelled" } })
      output.run(opts(), { block_id = "block:7" }, {})
      assert.equal(1, #f.prompts)
    end)
  end)

  it("fails and writes nothing when the pane is blank", function()
    local f = fake({ "Blank" }, { block = { format = { content = "  \n\n " } } })
    assert.has_error(function()
      output.run(opts(), { block_id = "block:7" }, {})
    end, "The pane has no output to save.")
    assert.equal(0, #f.prompts)
    assert.is_false(exists(vault .. "/Blank.md"))
  end)
end)
