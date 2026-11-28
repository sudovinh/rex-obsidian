local helper = require("spec.helper")
local qa = require("rex-obsidian.lib.quickadd")

local data = {
  choices = {
    {
      name = "Capture Task",
      type = "Capture",
      captureTo = "Inbox/{{VALUE:project}}.md",
      format = {
        enabled = true,
        format = "- [ ] {{VALUE}} {{VALUE:due|default:today}} {{VALUE:a,b}}",
      },
    },
    { name = "Work", type = "Multi", choices = { { name = "New Meeting", type = "Macro" } } },
    { name = "Capture Task", type = "Capture" },
  },
}

describe("quickadd", function()
  it("builds the tree and finds nested choices", function()
    local tree = qa.choices(data)
    assert.equal(3, #tree)
    assert.equal("Macro", qa.find(tree, "New Meeting").type)
    assert.is_nil(qa.find(tree, "Nope"))
    assert.same({ "Capture Task" }, qa.duplicates(tree))
  end)

  it("collects named values only", function()
    assert.same({ "project", "due" }, qa.named_values(qa.find(qa.choices(data), "Capture Task")))
    assert.same({}, qa.named_values(qa.find(qa.choices(data), "New Meeting")))
  end)

  it("trims names, ignores VALUE case, and de-duplicates in order", function()
    local choice = {
      type = "Template",
      raw = {
        format = { format = "{{value: b }} {{VALUE:a}} {{Value:b|x}}" },
        fileNameFormat = { format = "{{VALUE:c}} {{VALUE:a}}" },
        captureTo = "{{VALUE:d}}",
      },
    }
    assert.same({ "d", "c", "a", "b" }, qa.named_values(choice))
  end)

  it("tolerates malformed fields", function()
    local choice =
      { type = "Capture", raw = { format = "x", fileNameFormat = { format = 5 }, captureTo = {} } }
    assert.same({}, qa.named_values(choice))
    assert.same({}, qa.named_values({ type = "Capture" }))
    assert.same({}, qa.named_values(nil))
  end)

  it("tolerates malformed data", function()
    assert.same({}, qa.choices({}))
    assert.same({}, qa.choices(nil))
    assert.same({}, qa.choices({ choices = "x" }))
    local tree = qa.choices({ choices = { 1, "s", {}, { name = 5 }, { name = "ok" } } })
    assert.equal(1, #tree)
    assert.equal("ok", tree[1].name)
    assert.is_nil(tree[1].type)
    assert.same({}, qa.duplicates(tree))
  end)

  it("builds an encoded URI", function()
    assert.equal(
      "obsidian://quickadd?vault=My%20Vault&choice=Capture%20Task&value-project=R%26D%2Fx",
      qa.uri("My Vault", "Capture Task", { { "project", "R&D/x" } })
    )
    assert.equal("obsidian://quickadd?vault=v&choice=c", qa.uri("v", "c", {}))
    assert.equal("Caf%C3%A9", qa.urlencode("Café"))
    assert.equal("AZaz09-._~", qa.urlencode("AZaz09-._~"))
    assert.equal("%0A%25%2F%3A", qa.urlencode("\n%/:"))
  end)

  it("reads the real QuickAdd 2.x fixture", function()
    local fixture =
      helper.json.decode(helper.read("spec/fixtures/vault/.obsidian/plugins/quickadd/data.json"))
    local tree = qa.choices(fixture)
    assert.equal(5, #tree)
    local note = qa.find(tree, "New Note")
    assert.equal("Multi", note.type)
    assert.equal(2, #note.choices)
    assert.equal("Capture Task", qa.find(tree, "Capture Task").name)
    assert.same({}, qa.named_values(qa.find(tree, "Capture Task")))
    assert.same({}, qa.named_values(qa.find(tree, "New Person")))
    assert.same({ "New Person", "New Meeting" }, qa.duplicates(tree))
  end)
end)
