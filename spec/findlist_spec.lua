local helper = require("spec.helper")
local fl = require("rex-obsidian.lib.findlist")

describe("findlist.argv", function()
  it("builds BSD argv with prunes", function()
    assert.same({
      "find",
      "-H",
      "/v x",
      "-mindepth",
      "1",
      "(",
      "-name",
      ".*",
      "-o",
      "-path",
      "/v x/tpl",
      ")",
      "-prune",
      "-o",
      "-name",
      "*.md",
      "-exec",
      "stat",
      "-f",
      "%m\t%N",
      "{}",
      "+",
    }, fl.argv("/v x", { "tpl" }, "Darwin"))
  end)

  it("builds GNU argv with several prunes", function()
    assert.same({
      "find",
      "-H",
      "/v",
      "-mindepth",
      "1",
      "(",
      "-name",
      ".*",
      "-o",
      "-path",
      "/v/a",
      "-o",
      "-path",
      "/v/b/c",
      ")",
      "-prune",
      "-o",
      "-name",
      "*.md",
      "-printf",
      "%T@\t%P\n",
    }, fl.argv("/v", { "a", "b/c" }, "Linux"))
  end)

  it("uses BSD form for FreeBSD", function()
    local argv = fl.argv("/v", {}, "FreeBSD")
    assert.equal("stat", argv[#argv - 4])
  end)

  it("refuses other or unknown systems", function()
    assert.same({ nil, "Unsupported system: Windows_NT" }, { fl.argv("/v", {}, "Windows_NT") })
    assert.same({ nil, "Unsupported system: nil" }, { fl.argv("/v", {}, nil) })
  end)

  it("escapes glob characters in -path patterns", function()
    local argv = fl.argv("/v[1]", { "a*b?", "c\\d" }, "Linux")
    assert.equal("/v\\[1]/a\\*b\\?", argv[11])
    assert.equal("/v\\[1]/c\\\\d", argv[14])
  end)

  it("omits the -path group when nothing is pruned", function()
    assert.same({
      "find",
      "-H",
      "/v",
      "-mindepth",
      "1",
      "(",
      "-name",
      ".*",
      ")",
      "-prune",
      "-o",
      "-name",
      "*.md",
      "-printf",
      "%T@\t%P\n",
    }, fl.argv("/v", {}, "Linux"))
  end)
end)

describe("findlist.parse", function()
  it("parses GNU and BSD output", function()
    assert.same(
      { { rel = "a b/Café.md", mtime = 1700000000 } },
      fl.parse("1700000000.123\ta b/Café.md\n", "/v")
    )
    assert.same(
      { { rel = "Note.md", mtime = 1700000001 } },
      fl.parse("1700000001\t/v x/Note.md\n", "/v x")
    )
  end)

  it("skips blank and malformed lines", function()
    assert.same(
      { { rel = "a.md", mtime = 5 } },
      fl.parse("\nnotab\nabc\tx.md\n5\ta.md\n5\t\n", "/v")
    )
  end)
end)

describe("findlist.prune_list", function()
  it("turns ignore filters into prunes", function()
    local list, skipped =
      fl.prune_list({ templates_folder = "tpl", ignore = { "archive/", "/^x/", "/priv" } })
    assert.same({ "tpl", "archive", { prefix = "priv" } }, list)
    assert.same({ "/^x/" }, skipped)
  end)

  it("matches a prefix filter by prefix and a slash filter exactly", function()
    local argv = fl.argv("/v", { "tpl", { prefix = "pri*v" } }, "Linux")
    assert.equal("/v/tpl", argv[11])
    assert.equal("/v/pri\\*v*", argv[14])
  end)

  it("handles missing templates folder and ignore", function()
    assert.same({}, (fl.prune_list({})))
    assert.same({ "a/b" }, (fl.prune_list({ ignore = { "a/b//", "" } })))
  end)
end)

describe("findlist.items", function()
  it("sorts newest first and caps", function()
    local items, shown, total = fl.items(
      { { rel = "old.md", mtime = 1 }, { rel = "d/new.md", mtime = 2 } },
      1,
      60000,
      helper.json.encode
    )
    assert.same({ { id = "1", title = "new", subtitle = "d", icon = "document" } }, items)
    assert.equal(1, shown)
    assert.equal(2, total)
  end)

  it("maps item ids back to note paths", function()
    local items, _, _, rels = fl.items(
      { { rel = "old.md", mtime = 1 }, { rel = "d/new.md", mtime = 2 } },
      10,
      60000,
      helper.json.encode
    )
    assert.same({ "1", "2" }, { items[1].id, items[2].id })
    assert.same({ "d/new.md", "old.md" }, rels)
  end)

  it("stops before passing max_bytes", function()
    local entries = {
      { rel = "a.md", mtime = 3 },
      { rel = "b.md", mtime = 2 },
    }
    local one = #helper.json.encode({ id = "1", title = "a", icon = "document" }) + 1
    local items, shown, total = fl.items(entries, 10, one * 2 - 1, helper.json.encode)
    assert.equal(1, #items)
    assert.equal(1, shown)
    assert.equal(2, total)
    local _, shown2 = fl.items(entries, 10, one * 2, helper.json.encode)
    assert.equal(2, shown2)
  end)

  it("returns nothing when the first item alone exceeds max_bytes", function()
    local items, shown, total = fl.items({ { rel = "a.md", mtime = 1 } }, 10, 5, helper.json.encode)
    assert.same({}, items)
    assert.equal(0, shown)
    assert.equal(1, total)
  end)

  it("keeps the encoded payload under the budget for non-ASCII names", function()
    local entries = {}
    for i = 1, 3000 do
      entries[i] = { rel = "Café/Résumé " .. i .. ".md", mtime = i }
    end
    local items, shown, total = fl.items(entries, 3000, 60 * 1024, helper.json.encode)
    assert.is_true(#helper.json.encode(items) < 60 * 1024)
    assert.is_true(shown < total)
  end)
end)

describe("findlist.match", function()
  local entries = {
    { rel = "Inbox.md", mtime = 1 },
    { rel = "Work/Plan.md", mtime = 5 },
    { rel = "Home/Plan.md", mtime = 9 },
    { rel = "Home/Plan.md.md", mtime = 2 },
  }

  it("matches the note name, ignoring case", function()
    assert.equal("Inbox.md", fl.match(entries, "inbox"))
    assert.equal("Inbox.md", fl.match(entries, "INBOX.md"))
  end)

  it("matches the vault path with or without .md", function()
    assert.equal("Work/Plan.md", fl.match(entries, "work/plan"))
    assert.equal("Work/Plan.md", fl.match(entries, "Work/Plan.md"))
  end)

  it("prefers the newest of several matches", function()
    assert.equal("Home/Plan.md", fl.match(entries, "plan"))
  end)

  it("returns nil without a match", function()
    assert.is_nil(fl.match(entries, "Pla"))
    assert.is_nil(fl.match({}, "x"))
  end)
end)

describe("findlist trailing-slash vault", function()
  it("strips trailing slashes in argv and parse", function()
    assert.equal("/v", fl.argv("/v/", {}, "Linux")[3])
    assert.equal("/v", fl.argv("/v/", {}, "Darwin")[3])
    assert.equal("/v", fl.argv("/v//", {}, "Linux")[3])
    assert.same({ { rel = "a.md", mtime = 5 } }, fl.parse("5\t/v/a.md\n", "/v/"))
  end)
end)

describe("findlist.folders_argv and parse_folders", function()
  it("lists folders with the same prunes", function()
    local argv = fl.folders_argv("/v", { "tpl" })
    assert.same(
      { "find", "-H", "/v", "-mindepth", "1", "(", "-name", ".*" },
      { unpack(argv, 1, 8) }
    )
    assert.same({ "-prune", "-o", "-type", "d", "-print" }, { unpack(argv, #argv - 4) })
    assert.is_truthy(table.concat(argv, " "):find("/v/tpl", 1, true))
  end)

  it("returns sorted vault-relative folders", function()
    assert.same({ "a b", "b" }, fl.parse_folders("/v/b\n/v/a b\n", "/v"))
  end)
end)

describe("findlist grep", function()
  it("builds the grep argv", function()
    assert.same({
      "find",
      "-H",
      "/v",
      "-mindepth",
      "1",
      "(",
      "-name",
      ".*",
      "-o",
      "-path",
      "/v/tpl",
      ")",
      "-prune",
      "-o",
      "-name",
      "*.md",
      "-type",
      "f",
      "-exec",
      "grep",
      "-H",
      "-n",
      "--null",
      "-i",
      "-F",
      "-m",
      "1",
      "-e",
      "-x",
      "{}",
      "+",
    }, fl.grep_argv("/v/", { "tpl" }, "-x"))
  end)

  it("parses null-separated grep output", function()
    local out = "/v/a b.md\0" .. "3:has: colon\n" .. "junk\n" .. "/v/s/c.md\0" .. "10:  x  \n"
    assert.same({
      { rel = "a b.md", line = 3, text = "has: colon" },
      { rel = "s/c.md", line = 10, text = "  x  " },
    }, fl.parse_grep(out, "/v"))
  end)
end)
