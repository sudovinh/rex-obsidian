local config = require("rex-obsidian.lib.config")

describe("config", function()
  local logs
  local function log(l, m)
    logs[#logs + 1] = l .. ": " .. m
  end
  before_each(function()
    logs = {}
  end)

  describe("validate", function()
    it("fills defaults", function()
      local c = config.validate({}, log)
      assert.equal("float", c.open_in)
      assert.same({ 0.1, 0.1, 0.8, 0.8 }, c.float)
      assert.equal("daily", c.capture.target)
      assert.equal("end", c.capture.position)
      assert.equal("- {{time}} {{text}}", c.capture.format)
      assert.is_nil(c.capture.heading)
      assert.equal(200, c.save_output.lines)
      assert.is_true(c.quickadd)
      assert.same({}, c.daily)
      assert.same({}, c.actions)
      assert.same({}, logs)
    end)

    it("defaults choose_location to true and rejects non-booleans", function()
      assert.is_true(config.validate({}, log).choose_location)
      local c = config.validate({ choose_location = "no" }, log)
      assert.is_true(c.choose_location)
      assert.same({ "error: choose_location must be a boolean" }, logs)
    end)

    it("accepts nil opts", function()
      assert.equal("float", config.validate(nil, log).open_in)
      assert.same({}, logs)
    end)

    it("warns on unknown keys and defaults bad values", function()
      local c = config.validate({ open_in = "sideways", colour = 1 }, log)
      assert.equal("float", c.open_in)
      assert.same(
        { "warn: unknown option 'colour'", "error: open_in must be float, split, or tab" },
        logs
      )
    end)

    it("warns on unknown nested keys", function()
      config.validate({ capture = { colour = 1 } }, log)
      assert.same({ "warn: unknown option 'capture.colour'" }, logs)
    end)

    it("keeps valid values", function()
      local c = config.validate({
        vaults = { { name = "a", path = "/a" }, { name = "b", path = "/b" } },
        editor = { "nvim", "-R" },
        open_in = "tab",
        float = { 0, 0, 1, 1 },
        capture = {
          target = "Log.md",
          heading = "## Log",
          position = "start",
          format = "{{text}}",
        },
        daily = { folder = "Daily", format = "YYYY", template = "T", quickadd = "Q" },
        templates = "Templates",
        save_output = { lines = 50, folder = "Out" },
        quickadd = false,
      }, log)
      assert.same({}, logs)
      assert.equal(2, #c.vaults)
      assert.same({ "nvim", "-R" }, c.editor)
      assert.equal("tab", c.open_in)
      assert.same({ 0, 0, 1, 1 }, c.float)
      assert.equal("## Log", c.capture.heading)
      assert.equal("start", c.capture.position)
      assert.equal("Q", c.daily.quickadd)
      assert.equal("Templates", c.templates)
      assert.equal(50, c.save_output.lines)
      assert.equal("Out", c.save_output.folder)
      assert.is_false(c.quickadd)
    end)

    it("rejects bad vaults", function()
      local c = config.validate(
        { vaults = { { name = "a", path = "/a" }, { name = "a", path = "/b" } } },
        log
      )
      assert.is_nil(c.vaults)
      assert.same({ "error: vaults must be a list of { name, path } with unique names" }, logs)
      logs = {}
      c = config.validate({ vaults = { { name = "a" } } }, log)
      assert.is_nil(c.vaults)
      assert.equal(1, #logs)
    end)

    it("rejects bad editor", function()
      for _, bad in ipairs({ {}, { 1 }, "nvim" }) do
        logs = {}
        local c = config.validate({ editor = bad }, log)
        assert.is_nil(c.editor)
        assert.same({ "error: editor must be a non-empty list of strings" }, logs)
      end
    end)

    it("rejects bad float", function()
      for _, bad in ipairs({
        { 0.1, 0.1, 0.8 },
        { 0.5, 0.1, 0.8, 0.8 },
        { 0.1, 0.5, 0.8, 0.8 },
        { -1, 0, 1, 1 },
        { "a", 0, 1, 1 },
      }) do
        logs = {}
        local c = config.validate({ float = bad }, log)
        assert.same({ 0.1, 0.1, 0.8, 0.8 }, c.float)
        assert.same(
          { "error: float must be { x, y, w, h }, numbers from 0 to 1, fitting the screen" },
          logs
        )
      end
    end)

    it("rejects bad capture values", function()
      local c = config.validate({
        capture = { target = 1, heading = "Log", position = "middle", format = "no placeholder" },
      }, log)
      assert.equal("daily", c.capture.target)
      assert.is_nil(c.capture.heading)
      assert.equal("end", c.capture.position)
      assert.equal("- {{time}} {{text}}", c.capture.format)
      assert.same({
        "error: capture.format must be a string containing {{text}}",
        "error: capture.heading must be a Markdown heading like '## Log'",
        "error: capture.position must be end or start",
        'error: capture.target must be "daily" or a Markdown note path',
      }, logs)
    end)

    it("rejects empty, folder, and non-Markdown capture targets", function()
      for _, target in ipairs({ "", "/", "Work/", "Board.canvas", "Tasks.BASE" }) do
        logs = {}
        local c = config.validate({
          capture = { target = target },
          actions = { { name = "a", title = "A", capture = { target = target } } },
        }, log)
        assert.equal("daily", c.capture.target)
        assert.equal(0, #c.actions)
        assert.same({
          'error: capture.target must be "daily" or a Markdown note path',
          "error: action 'a': capture.target must be \"daily\" or a Markdown note path",
        }, logs)
      end
    end)

    it("rejects seven hashes as a heading", function()
      local c = config.validate({ capture = { heading = "####### x" } }, log)
      assert.is_nil(c.capture.heading)
      assert.equal(1, #logs)
    end)

    it("rejects bad daily, templates, save_output, quickadd", function()
      local c = config.validate({
        daily = { folder = 1, format = {}, template = true, quickadd = 2 },
        templates = 3,
        save_output = { lines = 0, folder = 4 },
        quickadd = "yes",
      }, log)
      assert.same({}, c.daily)
      assert.is_nil(c.templates)
      assert.equal(200, c.save_output.lines)
      assert.is_nil(c.save_output.folder)
      assert.is_true(c.quickadd)
      assert.equal(8, #logs)
      assert.equal("error: save_output.folder must be a string", logs[6])
      assert.equal("error: save_output.lines must be a positive integer", logs[7])
    end)

    it("drops a leading '/' from folders and templates", function()
      local c = config.validate({
        daily = { folder = "/Daily", template = "/T/Daily" },
        templates = "/",
        save_output = { folder = "/Logs" },
        capture = { target = "/Inbox" },
        actions = {
          { name = "a", title = "A", new = { folder = "/", template = "/T/Meeting" } },
          { name = "b", title = "B", capture = { target = "/Work/Log" } },
        },
      }, log)
      assert.same({ folder = "Daily", template = "T/Daily" }, c.daily)
      assert.equal("", c.templates)
      assert.equal("Logs", c.save_output.folder)
      assert.equal("Inbox", c.capture.target)
      assert.same({ folder = "", template = "T/Meeting" }, c.actions[1].new)
      assert.equal("Work/Log", c.actions[2].capture.target)
      assert.equal(0, #logs)
    end)

    it("rejects fractional lines", function()
      config.validate({ save_output = { lines = 1.5 } }, log)
      assert.equal(1, #logs)
    end)

    it("validates custom actions", function()
      local c = config.validate({
        actions = {
          {
            name = "work_log",
            title = "Capture to Work Log",
            capture = { target = "Work/Log.md" },
          },
          { name = "Bad Name", title = "x", capture = {} },
          { name = "two", title = "Two kinds", capture = {}, quickadd = "X" },
        },
      }, log)
      assert.equal(1, #c.actions)
      assert.equal("work_log", c.actions[1].name)
      assert.equal(2, #logs)
    end)

    it("validates custom action details", function()
      local c = config.validate({
        actions = {
          {
            name = "m",
            title = "M",
            new = { folder = "Meetings", template = "Meeting" },
            vault = "brain",
          },
          { name = "q", title = "Q", quickadd = "Capture Task" },
          { name = "notitle", capture = {} },
          { name = "none", title = "None" },
          { name = "badvault", title = "B", quickadd = "X", vault = 1 },
          { name = "badq", title = "B", quickadd = "" },
          { name = "badnew", title = "B", new = { folder = 1 } },
          { name = "badhead", title = "B", capture = { heading = "Log" } },
          { name = "badpos", title = "B", capture = { position = "x" } },
          { name = "m", title = "dup", quickadd = "X" },
          "junk",
        },
      }, log)
      assert.equal(2, #c.actions)
      assert.equal("brain", c.actions[1].vault)
      assert.equal("Meeting", c.actions[1].new.template)
      assert.equal("Capture Task", c.actions[2].quickadd)
      assert.equal(9, #logs)
      for _, l in ipairs(logs) do
        assert.matches("^error: ", l)
      end
    end)

    it("reserves the obsidian_ prefix", function()
      local c = config.validate({
        actions = { { name = "obsidian_capture", title = "x", quickadd = "Q" } },
      }, log)
      assert.same({}, c.actions)
      local msg = "error: action name 'obsidian_capture' is reserved; "
        .. "pick a name without the obsidian_ prefix"
      assert.same({ msg }, logs)
    end)

    it("warns on unknown action keys", function()
      local c = config.validate({
        actions = {
          { name = "a", title = "A", quickadd = "Q" },
          { name = "b", title = "B", quickadd = "Q", desc = "typo" },
        },
      }, log)
      assert.equal(2, #c.actions)
      assert.same({ "warn: unknown option 'actions[2].desc'" }, logs)
    end)

    it("rejects non-list actions", function()
      local c = config.validate({ actions = "x" }, log)
      assert.same({}, c.actions)
      assert.same({ "error: actions must be a list" }, logs)
    end)
  end)

  describe("state_path", function()
    it("prefers REX_CONFIG's directory", function()
      assert.equal(
        "/etc/rex/rex-obsidian.json",
        config.state_path({
          REX_CONFIG = "/etc/rex/config.toml",
          XDG_CONFIG_HOME = "/x",
          HOME = "/h",
        })
      )
    end)
    it("then XDG_CONFIG_HOME", function()
      assert.equal(
        "/x/rex/rex-obsidian.json",
        config.state_path({ XDG_CONFIG_HOME = "/x", HOME = "/h" })
      )
    end)
    it("then HOME", function()
      assert.equal(
        "/h/.config/rex/rex-obsidian.json",
        config.state_path({ REX_CONFIG = "", XDG_CONFIG_HOME = "", HOME = "/h" })
      )
    end)
  end)

  describe("state", function()
    it("rejects unknown versions", function()
      local s, err = config.decode_state({ version = 9 })
      assert.is_nil(s)
      assert.is_string(err)
    end)

    it("rejects non-tables", function()
      assert.is_nil(config.decode_state("x"))
    end)

    it("round-trips", function()
      local s = config.decode_state({
        version = 1,
        default = "a",
        vaults = { { name = "a", path = "/a" }, { name = 1, path = "/b" } },
        editor = { "nvim" },
      })
      assert.equal("a", s.default)
      assert.equal(1, #s.vaults)
      assert.same({ "nvim" }, s.editor)
      assert.same({
        version = 1,
        default = "a",
        vaults = { { name = "a", path = "/a" } },
        editor = { "nvim" },
      }, config.encode_state(s))
    end)

    it("round-trips last_folders with ~ keys", function()
      local s = config.decode_state({ version = 1, last_folders = { ["~/v"] = "a/b" } }, "/h")
      assert.same({ ["/h/v"] = "a/b" }, s.last_folders)
      assert.same({ ["~/v"] = "a/b" }, config.encode_state(s, "/h").last_folders)
    end)

    it("add_vault keeps last_folders", function()
      local s = config.decode_state({ version = 1, last_folders = { ["/v"] = "Ideas" } })
      assert.same({ ["/v"] = "Ideas" }, config.add_vault(s, "w", "/w").last_folders)
    end)

    it("drops malformed last_folders", function()
      assert.same({}, config.decode_state({ version = 1, last_folders = "x" }).last_folders)
      local s = config.decode_state({ version = 1, last_folders = { ["~/v"] = 3 } }, "/h")
      assert.same({}, s.last_folders)
      assert.is_nil(config.encode_state(s, "/h").last_folders)
    end)

    it("clears a default naming no vault", function()
      local s = config.decode_state({
        version = 1,
        default = "zzz",
        vaults = { { name = "a", path = "/a" } },
      })
      assert.is_nil(s.default)
      assert.equal("a", config.vault({ vaults = s.vaults, default = s.default }).name)
    end)

    it("keeps optional daily settings per vault", function()
      local s = config.decode_state({
        version = 1,
        daily = { folder = "Top" },
        vaults = {
          {
            name = "a",
            path = "/a",
            daily = { folder = "Journal", format = "YYYY/MM-DD", quickadd = 3, extra = "x" },
          },
          { name = "b", path = "/b", daily = {} },
          { name = "c", path = "/c", daily = "x" },
        },
      })
      assert.is_nil(s.daily)
      local want = { folder = "Journal", format = "YYYY/MM-DD", extra = "x" }
      assert.same(want, s.vaults[1].daily)
      assert.is_nil(s.vaults[2].daily)
      assert.is_nil(s.vaults[3].daily)
      local encoded = config.encode_state(s)
      assert.same(want, encoded.vaults[1].daily)
      local added = config.add_vault(s, "d", "/d")
      assert.same(want, added.vaults[1].daily)
      assert.is_nil(added.vaults[4].daily)
      assert.same(want, config.add_vault(s, "a2", "/a").vaults[3].daily)
    end)

    it("accepts older versions", function()
      assert.same({}, config.decode_state({ version = 0 }).vaults)
      assert.is_nil(config.decode_state({ version = "1" }))
      assert.is_nil(config.decode_state({}))
    end)

    it("keeps unknown top-level keys when rewriting", function()
      local s = config.decode_state({
        version = 1,
        default = "a",
        vaults = { { name = "a", path = "/a" } },
        theme = { dark = true },
      })
      assert.is_nil(s.theme)
      local encoded = config.encode_state(s)
      assert.same({ dark = true }, encoded.theme)
      assert.equal(1, encoded.version)
      assert.equal("a", encoded.default)
      encoded = config.encode_state(config.add_vault(s, "b", "/b"))
      assert.same({ dark = true }, encoded.theme)
      assert.equal(2, #encoded.vaults)
    end)

    it("keeps unknown keys on vaults and in daily when rewriting", function()
      local s = config.decode_state({
        version = 1,
        vaults = {
          { name = "a", path = "/a", color = "red", daily = { folder = "J", week = { n = 1 } } },
          { name = "b", path = "/b", daily = { week = 2 } },
        },
      })
      local want_a =
        { name = "a", path = "/a", color = "red", daily = { folder = "J", week = { n = 1 } } }
      local want_b = { name = "b", path = "/b", daily = { week = 2 } }
      assert.same({ want_a, want_b }, config.encode_state(s).vaults)
      local added = config.encode_state(config.add_vault(s, "c", "/c"))
      assert.same({ want_a, want_b, { name = "c", path = "/c" } }, added.vaults)
      local renamed = config.encode_state(config.add_vault(s, "a2", "/a"))
      want_a.name = "a2"
      assert.same({ want_b, want_a }, renamed.vaults)
    end)

    it("expands ~ paths on read and writes paths under home as ~", function()
      local s = config.decode_state({
        version = 1,
        vaults = {
          { name = "a", path = "~/Notes/" },
          { name = "b", path = "/srv/notes" },
          { name = "c", path = "/Users/me/Work" },
        },
      }, "/Users/me")
      assert.same(
        { "/Users/me/Notes", "/srv/notes", "/Users/me/Work" },
        { s.vaults[1].path, s.vaults[2].path, s.vaults[3].path }
      )
      local encoded = config.encode_state(s, "/Users/me")
      assert.same(
        { "~/Notes", "/srv/notes", "~/Work" },
        { encoded.vaults[1].path, encoded.vaults[2].path, encoded.vaults[3].path }
      )
      assert.equal("/Users/me/Notes", s.vaults[1].path)
    end)

    it("finds a saved ~ vault by its full path when added again", function()
      local s = config.decode_state({
        version = 1,
        vaults = { { name = "a", path = "~/Notes", daily = { folder = "J" } } },
      }, "/Users/me")
      local added = config.add_vault(s, "a", "/Users/me/Notes")
      assert.equal(1, #added.vaults)
      assert.same({ folder = "J" }, added.vaults[1].daily)
    end)

    it("renames duplicate vault names instead of dropping them", function()
      local s = config.decode_state({
        version = 1,
        default = "a",
        vaults = {
          { name = "a", path = "/a" },
          { name = "a", path = "/b" },
          { name = "a 2", path = "/c" },
          { name = "a", path = "/d" },
        },
      })
      local names = {}
      for i, v in ipairs(s.vaults) do
        names[i] = v.name .. "=" .. v.path
      end
      assert.same({ "a=/a", "a 3=/b", "a 2=/c", "a 4=/d" }, names)
      assert.equal("a", s.default)
    end)

    it("decodes a state with no vaults", function()
      local s = config.decode_state({ version = 1 })
      assert.same({}, s.vaults)
    end)
  end)

  describe("effective", function()
    it("prefers setup vaults over state", function()
      local eff = config.effective(
        config.validate({ vaults = { { name = "a", path = "/a" } } }, log),
        { version = 1, default = "b", vaults = { { name = "b", path = "/b" } } }
      )
      assert.equal("a", eff.default)
      assert.equal(1, #eff.vaults)
    end)

    it("uses state when setup has none", function()
      local eff = config.effective(config.validate({}, log), {
        version = 1,
        default = "b",
        vaults = { { name = "a", path = "/a" }, { name = "b", path = "/b" } },
        editor = { "vim" },
      })
      assert.equal("b", eff.default)
      assert.equal(2, #eff.vaults)
      assert.same({ "vim" }, eff.editor)
    end)

    it("prefers setup editor", function()
      local eff = config.effective(
        config.validate({ editor = { "nvim" } }, log),
        { version = 1, editor = { "vim" }, vaults = {} }
      )
      assert.same({ "nvim" }, eff.editor)
    end)

    it("copes with no state", function()
      local eff = config.effective(config.validate({}, log), nil)
      assert.same({}, eff.vaults)
      assert.is_nil(eff.default)
    end)
  end)

  describe("add_vault", function()
    it("adds without dropping others", function()
      local s = config.add_vault(
        { version = 1, vaults = { { name = "a", path = "/a" } }, default = "a" },
        "b",
        "/b"
      )
      assert.equal(2, #s.vaults)
      assert.equal("a", s.default)
    end)

    it("replaces the same path", function()
      local s = config.add_vault(
        { version = 1, vaults = { { name = "a", path = "/a" } }, default = "a" },
        "new",
        "/a"
      )
      assert.same({ { name = "new", path = "/a" } }, s.vaults)
      assert.equal("new", s.default)
    end)

    it("replaces the same name", function()
      local s = config.add_vault({
        version = 1,
        vaults = { { name = "a", path = "/a" }, { name = "b", path = "/b" } },
        default = "b",
      }, "b", "/c")
      assert.same({ { name = "a", path = "/a" }, { name = "b", path = "/c" } }, s.vaults)
      assert.equal("b", s.default)
    end)

    it("sets default when none, without mutating input", function()
      local input = { version = 1, vaults = {} }
      local s = config.add_vault(input, "a", "/a")
      assert.equal("a", s.default)
      assert.same({}, input.vaults)
    end)
  end)

  describe("vault", function()
    local eff =
      { default = "b", vaults = { { name = "a", path = "/a" }, { name = "b", path = "/b" } } }
    it("finds by name", function()
      assert.equal("/a", config.vault(eff, "a").path)
    end)
    it("uses the default", function()
      assert.equal("/b", config.vault(eff, nil).path)
    end)
    it("falls back to the first vault", function()
      assert.equal("/a", config.vault({ vaults = eff.vaults }, nil).path)
    end)
    it("errors on unknown name", function()
      local v, err = config.vault(eff, "zzz")
      assert.is_nil(v)
      assert.matches("zzz", err)
    end)
    it("errors when none configured", function()
      local v, err = config.vault({ vaults = {} }, nil)
      assert.is_nil(v)
      assert.is_string(err)
    end)
  end)
end)
