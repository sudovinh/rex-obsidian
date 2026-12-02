-- luacheck: globals rex
local helper = require("spec.helper")
local config = require("rex-obsidian.lib.config")
local location = require("rex-obsidian.lib.location")
local settings = require("rex-obsidian.lib.settings")
local find = require("rex-obsidian.lib.cmd.find")

local p = io.popen("uname -s")
local HOST_OS = p:read("*l")
p:close()

describe("location", function()
  local vault

  local function make_run(given)
    given = given or {}
    local files = {
      ["app.json"] = { userIgnoreFilters = { "Archive/" } },
      ["templates.json"] = { folder = "Templates" },
    }
    return {
      opts = config.validate(given, function() end),
      vault = { name = "v", path = vault },
      settings = settings.resolve(files, {}),
      os_name = HOST_OS,
    }
  end

  local function fake(answers)
    return helper.fake_rex({ uname = HOST_OS, answers = answers })
  end

  local function ids(items)
    local out = {}
    for i, item in ipairs(items) do
      out[i] = item.id
    end
    return out
  end

  before_each(function()
    vault = helper.tmpdir()
    for _, d in ipairs({ "a", "b [x]", ".hidden", "Templates", "Archive" }) do
      os.execute("mkdir -p '" .. vault .. "/" .. d .. "'")
    end
  end)
  -- Some tests lower the caps; restore them even when a test fails.
  local max_items, max_bytes = find.MAX_ITEMS, location.MAX_BYTES
  after_each(function()
    find.MAX_ITEMS, location.MAX_BYTES = max_items, max_bytes
    helper.restore()
  end)

  describe("folder", function()
    it("lists vault folders, default first", function()
      local f = fake({ "a" })
      location.folder(make_run(), {}, {}, "b [x]")
      local items = f.prompts[1].items
      assert.same({ "b [x]", "/", "a" }, ids(items))
      assert.equal("default", items[1].detail)
      assert.equal("folder", items[1].icon)
    end)

    it("lists the last folder first", function()
      local f = fake({ "a" })
      location.folder(make_run(), {}, {}, "a", nil, "b [x]")
      local items = f.prompts[1].items
      assert.same({ "b [x]", "a", "/" }, ids(items))
      assert.same({ "last used", "default" }, { items[1].detail, items[2].detail })
    end)

    it("lists one item when last equals default", function()
      local f = fake({ "a" })
      location.folder(make_run(), {}, {}, "a", nil, "a")
      local items = f.prompts[1].items
      assert.same({ "a", "/", "b [x]" }, ids(items))
      assert.equal("default", items[1].detail)
    end)

    it("lists the root as last used", function()
      local f = fake({ "a" })
      location.folder(make_run(), {}, {}, "a", nil, "")
      local items = f.prompts[1].items
      assert.same({ "/", "a", "b [x]" }, ids(items))
      assert.equal("last used", items[1].detail)
      assert.equal("default", items[2].detail)
    end)

    it("ignores a last folder that is now hidden", function()
      local f = fake({ "a" })
      location.folder(make_run(), {}, {}, "a", nil, "Templates")
      assert.equal("a", f.prompts[1].items[1].id)
      location.folder(make_run(), {}, {}, "a", nil, ".hidden")
      assert.equal("a", f.prompts[2].items[1].id)
    end)

    it("ignores a last folder that is gone", function()
      local f = fake({ "a" })
      location.folder(make_run(), {}, {}, "a", nil, "nope")
      assert.same({ "a", "/", "b [x]" }, ids(f.prompts[1].items))
    end)

    it("reports asked only for picks", function()
      fake({ "a", { text = "new" } })
      assert.same({ "a", true }, { location.folder(make_run(), {}, {}, "") })
      assert.same({ "new", true }, { location.folder(make_run(), {}, {}, "") })
      assert.is_nil(select(2, location.folder(make_run(), {}, { folder = "a" }, "")))
      assert.is_nil(select(2, location.folder(make_run(), { origin = "cli" }, {}, "a")))
    end)

    it("returns the root as an empty string", function()
      fake({ "/" })
      assert.equal("", location.folder(make_run(), {}, {}, "a"))
    end)

    it("skips the question when the vault has no folders", function()
      os.execute("rm -r '" .. vault .. "/a' '" .. vault .. "/b [x]'")
      local f = fake({})
      assert.equal("", location.folder(make_run(), {}, {}, ""))
      assert.equal(0, #f.prompts)
    end)

    it("asks when the default is not the root, even with no folders", function()
      os.execute("rm -r '" .. vault .. "/a' '" .. vault .. "/b [x]'")
      local f = fake({ "/" })
      assert.equal("", location.folder(make_run(), {}, {}, "Inbox"))
      assert.same({ "Inbox", "/" }, ids(f.prompts[1].items))
    end)

    it("uses folder= without asking", function()
      local f = fake({})
      assert.equal("a", location.folder(make_run(), {}, { folder = "a" }, ""))
      assert.equal(0, #f.prompts)
    end)

    it("uses the default from the command line", function()
      local f = fake({})
      assert.equal("a", location.folder(make_run(), { origin = "cli" }, {}, "a"))
      assert.equal(0, #f.prompts)
    end)

    it("uses the default when choose_location is false", function()
      local f = fake({})
      assert.equal("a", location.folder(make_run({ choose_location = false }), {}, {}, "a"))
      assert.equal(0, #f.prompts)
    end)

    it("returns a typed new folder", function()
      fake({ { text = " new/sub/ " } })
      assert.equal("new/sub", location.folder(make_run(), {}, {}, ""))
    end)

    it("refuses paths outside the vault", function()
      fake({ { text = "../x" }, { text = "/a/../../x" } })
      assert.has_error(function()
        location.folder(make_run(), {}, {}, "")
      end, location.INSIDE)
      assert.has_error(function()
        location.folder(make_run(), {}, {}, "")
      end, location.INSIDE)
    end)

    it("reads a leading slash as the vault root", function()
      fake({ { text = "/Projects/new" } })
      assert.equal("Projects/new", location.folder(make_run(), {}, {}, ""))
      assert.equal("notes", location.folder(make_run(), {}, { folder = "/notes" }, ""))
      assert.equal("x/y", location.folder(make_run(), {}, { folder = vault .. "/x/y" }, ""))
    end)

    it("uses the default when the folders can't be listed", function()
      local f = helper.fake_rex({
        uname = HOST_OS,
        exec = function(argv)
          if argv[1] == "find" then
            return nil, "find timed out"
          end
        end,
      })
      assert.equal("a", location.folder(make_run(), {}, {}, "a"))
      assert.equal(0, #f.prompts)
      assert.equal("warn", f.logs[#f.logs].level)
    end)

    it("returns nil when cancelled", function()
      fake({ { nil, "cancelled" } })
      assert.is_nil(location.folder(make_run(), {}, {}, ""))
    end)

    it("caps the folder list and says so", function()
      local max = find.MAX_ITEMS
      find.MAX_ITEMS = 2
      local f = fake({ { text = "zzz" } })
      assert.equal("zzz", location.folder(make_run(), {}, {}, ""))
      find.MAX_ITEMS = max
      assert.same({ "/", "a" }, ids(f.prompts[1].items))
      assert.equal("Showing 2 of 3; type a path for any", f.prompts[1].placeholder)
    end)

    it("caps the folder list by size", function()
      local max = location.MAX_BYTES
      location.MAX_BYTES = 120
      local f = fake({ { nil, "cancelled" } })
      location.folder(make_run(), {}, {}, "")
      location.MAX_BYTES = max
      assert.is_true(#f.prompts[1].items < 3)
      assert.is_truthy(f.prompts[1].placeholder:find("^Showing"))
    end)

    it("does not list a slashed default twice", function()
      local f = fake({ "a" })
      location.folder(make_run(), {}, {}, "/a/")
      assert.same({ "a", "/", "b [x]" }, ids(f.prompts[1].items))
    end)

    it("uses the given title", function()
      local f = fake({ "a" })
      location.folder(make_run(), {}, {}, "", "Obsidian: Save: Folder")
      assert.equal("Obsidian: Save: Folder", f.prompts[1].title)
    end)
  end)

  describe("note", function()
    before_each(function()
      helper.write(vault .. "/n1.md", "")
      helper.write(vault .. "/sub/n2.md", "")
      os.execute("touch -t 202601010000 '" .. vault .. "/n1.md'")
      os.execute("touch -t 202602010000 '" .. vault .. "/sub/n2.md'")
    end)

    it("offers the daily note first, then notes newest first", function()
      local f = fake({ "daily" })
      assert.equal("daily", location.note(make_run(), {}, {}, "daily"))
      local items = f.prompts[1].items
      assert.equal("Today's daily note", items[1].title)
      assert.equal("daily", items[1].id)
      assert.equal("n2", items[2].title)
      assert.equal("n1", items[3].title)
      assert.equal(3, #items)
    end)

    it("keeps the note list within the cap, lead items included", function()
      local max = find.MAX_ITEMS
      find.MAX_ITEMS = 2
      local f = fake({ "daily" })
      location.note(make_run(), {}, {}, "daily")
      find.MAX_ITEMS = max
      assert.same({ "daily", "1" }, ids(f.prompts[1].items))
      assert.equal("Showing 2 of 3; type a name for any", f.prompts[1].placeholder)
    end)

    it("refuses an empty note=", function()
      fake({})
      assert.has_error(function()
        location.note(make_run(), {}, { note = " " }, "daily")
      end, location.INSIDE)
    end)

    it("returns the picked note path", function()
      fake({ "1" })
      assert.equal("sub/n2.md", location.note(make_run(), {}, {}, "daily"))
    end)

    it("returns a typed new note with .md", function()
      fake({ { text = "ideas" } })
      assert.equal("ideas.md", location.note(make_run(), {}, {}, "daily"))
    end)

    it("returns an existing note matched by name", function()
      fake({ { text = "n1" } })
      assert.equal("n1.md", location.note(make_run(), {}, {}, "daily"))
    end)

    it("puts a default note first and lists it once", function()
      local f = fake({ { nil, "cancelled" } })
      location.note(make_run(), {}, {}, "n1.md")
      local items = f.prompts[1].items
      assert.equal("n1", items[1].title)
      assert.equal("default", items[1].detail)
      assert.equal("daily", items[2].id)
      assert.equal(3, #items)
    end)

    it("skips the question when only one item would be offered", function()
      os.execute("rm -r '" .. vault .. "/n1.md' '" .. vault .. "/sub'")
      local f = fake({})
      assert.equal("daily", location.note(make_run(), {}, {}, "daily"))
      assert.equal(0, #f.prompts)
    end)

    it("still asks when the default note is the only note", function()
      os.execute("rm -r '" .. vault .. "/n1.md' '" .. vault .. "/sub'")
      helper.write(vault .. "/only.md", "")
      local f = fake({ "daily" })
      assert.equal("daily", location.note(make_run(), {}, {}, "only.md"))
      assert.same({ "default", "daily" }, ids(f.prompts[1].items))
    end)

    it("uses note= and the default without asking", function()
      local f = fake({})
      assert.equal("x.md", location.note(make_run(), {}, { note = "x" }, "daily"))
      assert.equal("daily", location.note(make_run(), {}, { note = "daily" }, "n1.md"))
      assert.equal("n1.md", location.note(make_run(), { origin = "api" }, {}, "n1.md"))
      assert.equal("daily", location.note(make_run({ choose_location = false }), {}, {}, "daily"))
      assert.equal(0, #f.prompts)
    end)

    it("uses the default when the notes can't be listed", function()
      local f = fake({})
      local run = make_run()
      run.os_name = "Plan9"
      assert.equal("daily", location.note(run, {}, {}, "daily"))
      assert.equal(0, #f.prompts)
      assert.equal("warn", f.logs[#f.logs].level)
    end)

    it("refuses paths outside the vault and returns nil when cancelled", function()
      fake({ { text = "../x" }, { nil, "cancelled" } })
      assert.has_error(function()
        location.note(make_run(), {}, {}, "daily")
      end, location.INSIDE)
      assert.is_nil(location.note(make_run(), {}, {}, "daily"))
    end)
  end)
end)
