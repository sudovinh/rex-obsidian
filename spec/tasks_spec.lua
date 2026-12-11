local tasks = require("rex-obsidian.lib.tasks")

describe("spotting open tasks", function()
  it("spots open tasks with any bullet or number", function()
    for _, line in ipairs({ "- [ ] a", "* [ ] a", "+ [ ] a", "  - [ ] a", "1. [ ] a", "2) [ ]" }) do
      assert.truthy(tasks.complete(line, 1), line)
    end
  end)

  it("skips done tasks, other states, and plain text", function()
    for _, line in ipairs({ "- [x] a", "- [/] a", "- [ ]a", "-[ ] a", "x [ ] a", "> - [ ] a" }) do
      assert.is_nil(tasks.complete(line, 1), line)
    end
  end)
end)

describe("tasks.label", function()
  it("drops the marker", function()
    assert.equal("call Sam", tasks.label("  - [ ]   call Sam  "))
    assert.equal("x [ ] y", tasks.label("3. [ ] x [ ] y"))
    assert.equal("", tasks.label("- [ ]"))
  end)
end)

describe("tasks.complete", function()
  it("checks the box on that line only", function()
    local text = "# T\n- [ ] a\n  - [ ] b [ ]\n"
    assert.equal("# T\n- [ ] a\n  - [x] b [ ]\n", tasks.complete(text, 3))
    assert.equal("# T\n- [x] a\n  - [ ] b [ ]\n", tasks.complete(text, 2))
  end)

  it("keeps CRLF and a missing final newline", function()
    assert.equal("x\r\n1. [x] a\r\n", tasks.complete("x\r\n1. [ ] a\r\n", 2))
    assert.equal("- [x] a", tasks.complete("- [ ] a", 1))
  end)

  it("returns the label and checks it when asked", function()
    assert.same({ "- [x] a\n", "a" }, { tasks.complete("- [ ] a\n", 1, "a") })
    assert.same({ nil, 'line 1 is now "b", not "a"' }, { tasks.complete("- [ ] b\n", 1, "a") })
  end)

  it("refuses lines that are not open tasks", function()
    assert.same({ nil, "line 1 is not an open task" }, { tasks.complete("- [x] a\n", 1) })
    assert.same({ nil, "line 3 is past the end of the note" }, { tasks.complete("a\n", 3) })
    assert.same({ nil, "line 2 is past the end of the note" }, { tasks.complete("a\n", 2) })
    assert.same({ nil, "line 2 is not an open task" }, { tasks.complete("a\nb", 2) })
  end)
end)
