local notes = require("rex-obsidian.lib.notes")

describe("notes", function()
  local doc = "---\ntags: [x]\n---\n# Day\n\n## Log\n- one\n\n## Tasks\n- t\n"

  it("appends with exactly one newline between", function()
    assert.equal("- a\n", notes.append_suffix("", "- a"))
    assert.equal("\n- a\n", notes.append_suffix("text", "- a"))
    assert.equal("- a\n", notes.append_suffix("text\n", "- a"))
    assert.equal("\r\n- a\r\n", notes.append_suffix("x\r\ny", "- a"))
  end)

  it("inserts at the end of a section", function()
    assert.equal(
      "---\ntags: [x]\n---\n# Day\n\n## Log\n- one\n- two\n\n## Tasks\n- t\n",
      notes.insert(doc, "- two", { heading = "## Log", position = "end" })
    )
  end)

  it("inserts at the start of a section", function()
    assert.equal(
      "---\ntags: [x]\n---\n# Day\n\n## Log\n- two\n- one\n\n## Tasks\n- t\n",
      notes.insert(doc, "- two", { heading = "## Log", position = "start" })
    )
  end)

  it("creates a missing heading at the end", function()
    assert.equal("a\n\n## Inbox\n- x\n", notes.insert("a\n", "- x", { heading = "## Inbox" }))
    assert.equal("## Inbox\n- x\n", notes.insert("", "- x", { heading = "## Inbox" }))
    assert.equal("a\n\n## Inbox\n- x\n", notes.insert("a\n\n", "- x", { heading = "## Inbox" }))
  end)

  it("ignores headings in frontmatter and code", function()
    local d = "---\n## Log: fake\n---\n```\n## Log\n```\n## Log\n- one\n"
    assert.equal(
      "---\n## Log: fake\n---\n```\n## Log\n```\n## Log\n- one\n- two\n",
      notes.insert(d, "- two", { heading = "## Log" })
    )
  end)

  it("closes fences only with a matching fence", function()
    local d = "````\n```\n## Log\n````\n## Log\n- one\n"
    assert.equal(
      "````\n```\n## Log\n````\n## Log\n- one\n- two\n",
      notes.insert(d, "- two", { heading = "## Log" })
    )
    local t = "~~~\n## Log\n```\n~~~\n## Log\n"
    assert.equal(
      "~~~\n## Log\n```\n~~~\n## Log\n- two\n",
      notes.insert(t, "- two", { heading = "## Log" })
    )
  end)

  it("ends a section at a heading of the same or higher level only", function()
    local d = "## Log\n- one\n### Sub\n- s\n## Next\n"
    assert.equal(
      "## Log\n- one\n### Sub\n- s\n- two\n## Next\n",
      notes.insert(d, "- two", { heading = "## Log" })
    )
    assert.equal(
      "## A\n- a\n- two\n# B\n",
      notes.insert("## A\n- a\n# B\n", "- two", { heading = "## A" })
    )
  end)

  it("runs a section to the end of the file", function()
    assert.equal(
      "## Log\n- one\n- two\n",
      notes.insert("## Log\n- one\n", "- two", { heading = "## Log" })
    )
    assert.equal("## Log\n- two\n", notes.insert("## Log", "- two", { heading = "## Log" }))
    assert.equal(
      "## Log\n- one\n- two\n",
      notes.insert("## Log\n- one", "- two", { heading = "## Log" })
    )
  end)

  it("inserts after frontmatter at file start", function()
    assert.equal(
      "---\na: 1\n---\n- x\nbody\n",
      notes.insert("---\na: 1\n---\nbody\n", "- x", { position = "start" })
    )
    assert.equal("- x\nbody\n", notes.insert("body\n", "- x", { position = "start" }))
    assert.equal("- x\n", notes.insert("", "- x", { position = "start" }))
  end)

  it("treats frontmatter only on the first line", function()
    local d = "\n---\na: 1\n---\nbody\n"
    assert.equal("- x\n" .. d, notes.insert(d, "- x", { position = "start" }))
  end)

  it("appends when there is no heading and position is end", function()
    assert.equal("a\n- x\n", notes.insert("a\n", "- x", {}))
    assert.equal("a\n- x\n", notes.insert("a", "- x", { position = "end" }))
    assert.equal("- x\n", notes.insert("", "- x"))
  end)

  it("keeps every existing byte for a CRLF document", function()
    local crlf = "---\r\na: 1\r\n---\r\n# Day\r\n\r\n## Log\r\n- one \r\n\r\n## Tasks\r\n- t\r\n"
    local entry = "- two"
    local cases = {
      { heading = "## Log", position = "end" },
      { heading = "## Log", position = "start" },
      { position = "start" },
      { position = "end" },
      { heading = "## Inbox" },
    }
    for _, opts in ipairs(cases) do
      local out = notes.insert(crlf, entry, opts)
      local at = out:find("- two\r\n", 1, true)
      assert.is_truthy(at)
      local without = out:sub(1, at - 1) .. out:sub(at + #"- two\r\n")
      if opts.heading == "## Inbox" then
        without = without:gsub("\r\n## Inbox\r\n", "", 1)
      end
      assert.equal(crlf, without)
    end
  end)

  it("uses the document's line ending for multi-line entries", function()
    assert.equal("a\r\n- x\r\n  y\r\n", notes.insert("a\r\n", "- x\n  y", {}))
  end)

  it("rejects heading values that are not Markdown headings", function()
    for _, h in ipairs({ "Log", "#Log", "   ", "####### Log" }) do
      local out, err = notes.insert("## Log\n- a\n", "- x", { heading = h })
      assert.is_nil(out)
      assert.is_string(err)
    end
    local _, err = notes.insert("a\n", "- x", { heading = "Log" })
    assert.equal("heading must start with 1 to 6 '#' and a space, got 'Log'", err)
  end)

  it("reports when an insert needs a rewrite", function()
    assert.is_true(notes.needs_rewrite({ heading = "## Log" }))
    assert.is_true(notes.needs_rewrite({ position = "start" }))
    assert.is_false(notes.needs_rewrite({ position = "end" }))
    assert.is_false(notes.needs_rewrite({}))
    assert.is_false(notes.needs_rewrite(nil))
  end)

  it("indents continuation lines", function()
    assert.equal(
      "- 09:00 first\n  second\n  third",
      notes.entry_lines("- 09:00 first", { "second", "third" })
    )
    assert.equal("- a", notes.entry_lines("- a", {}))
  end)

  it("fences output containing backticks", function()
    assert.equal("````\na ``` b\n````", notes.fence("a ``` b"))
    assert.equal("```\nplain\n```", notes.fence("plain"))
  end)
end)
