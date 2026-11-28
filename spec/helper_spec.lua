-- luacheck: globals rex
local helper = require("spec.helper")

describe("fake rex", function()
  after_each(function()
    helper.restore()
  end)

  it("answers env and uname and records execs", function()
    local fake = helper.fake_rex({ env = { HOME = "/h", A = "b" }, uname = "Linux" })
    local env = rex.exec({ "env" }).stdout
    assert.is_truthy(env:find("HOME=/h\n", 1, true))
    assert.is_truthy(env:find("A=b\n", 1, true))
    assert.equals("Linux\n", rex.exec({ "uname", "-s" }).stdout)
    assert.same({ "uname", "-s" }, fake.execs[2])
  end)

  it("consults opts.exec first and falls through on nil", function()
    local fake = helper.fake_rex({
      exec = function(argv)
        if argv[1] == "magic" then
          return { code = 0, stdout = "ok", stderr = "", ok = true, timed_out = false }
        end
      end,
    })
    assert.equals("ok", rex.exec({ "magic" }).stdout)
    assert.equals("a b\n", rex.exec({ "echo", "a b" }).stdout)
    assert.equals(2, #fake.execs)
  end)

  it("decodes JSON like Rex: value, or nil and a message", function()
    helper.fake_rex()
    assert.equals(1, rex.json.decode('{"a":1}').a)
    local v, err = rex.json.decode("{nope")
    assert.is_nil(v)
    assert.is_string(err)
  end)

  it("quotes embedded single quotes", function()
    helper.fake_rex()
    assert.equals("it's $HOME\n", rex.exec({ "echo", "it's $HOME" }).stdout)
  end)

  it("reports exit codes", function()
    helper.fake_rex()
    local res = rex.exec({ "false" })
    assert.equals(1, res.code)
    assert.is_false(res.ok)
  end)

  it("captures stderr apart from stdout", function()
    helper.fake_rex()
    local res = rex.exec({ "sh", "-c", "echo out; echo err >&2; exit 3" })
    assert.equals("out\n", res.stdout)
    assert.equals("err\n", res.stderr)
    assert.equals(3, res.code)
  end)

  it("records rex.exec.start calls", function()
    local fake = helper.fake_rex()
    assert.is_table(rex.exec.start({ "x" }, { detach = true }))
    assert.same({ { argv = { "x" }, opts = { detach = true } } }, fake.starts)
  end)

  it("returns prompt answers and records prompts", function()
    local fake = helper.fake_rex({ answers = { "one", { nil, "cancelled" } } })
    assert.equals("one", rex.ui.input({ title = "t" }))
    local v, err = rex.ui.pick({ title = "p" })
    assert.is_nil(v)
    assert.equals("cancelled", err)
    assert.equals(2, #fake.prompts)
  end)

  it("records session calls and block calls", function()
    local fake = helper.fake_rex({ block = { read = "r" } })
    local res = rex.session.create({ name = "n" })
    assert.same({ "block:1" }, res.block_ids)
    assert.equals("create", fake.calls[1].name)
    assert.equals("n", fake.calls[1].args.name)
    assert.equals("r", rex.block.call("c", "read", {}))
  end)

  it("returns nil and a reason for { nil, reason } answers, and builds layouts", function()
    helper.fake_rex({ answers = { { nil, "busy" }, { text = "x" } } })
    local v, why = rex.ui.input({ title = "t" })
    assert.is_nil(v)
    assert.equals("busy", why)
    assert.same({ text = "x" }, rex.ui.pick({ title = "t", items = {} }))
    assert.same(
      { kind = "block", flavor = "f", options = { cwd = "/" } },
      rex.layout.block({ flavor = "f", options = { cwd = "/" } })
    )
  end)

  it("rejects unknown session arguments and runs session functions", function()
    local fake = helper.fake_rex({
      session = {
        new_window = function()
          return nil, "nope"
        end,
      },
    })
    local res, err = rex.session.new_split({ block_id = "b", direction = "horizontal" })
    assert.is_nil(res)
    assert.equals("unknown argument 'block_id'", err)
    assert.is_table(rex.session.new_split({ anchor_id = "b", direction = "horizontal" }))
    assert.is_table(rex.session.new_layer({ bounds = {}, focus = true, layout = {} }))
    assert.is_nil(rex.session.focus_block({ id = "b" }))
    res, err = rex.session.new_window({})
    assert.is_nil(res)
    assert.equals("nope", err)
    assert.equals(5, #fake.calls)
  end)

  it("records logs and clears on restore", function()
    local fake = helper.fake_rex()
    rex.log("warn", "hi")
    assert.same({ { level = "warn", msg = "hi" } }, fake.logs)
    helper.restore()
    assert.is_nil(rex)
  end)

  it("raises on duplicate pick ids like Rex", function()
    helper.fake_rex({})
    assert.has_error(function()
      rex.ui.pick({ items = { { id = "a" }, { id = "a" } } })
    end)
  end)
end)
