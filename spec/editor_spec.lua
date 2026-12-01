local helper = require("spec.helper")
local editor = require("rex-obsidian.lib.editor")

describe("editor", function()
  after_each(function()
    helper.restore()
  end)

  it("recognises the marker", function()
    assert.is_true(editor.is_env({ "$EDITOR" }))
    assert.is_false(editor.is_env({ "$EDITOR", "x" }))
    assert.is_false(editor.is_env({ "vim" }))
    assert.is_false(editor.is_env(nil))
  end)

  it("recognises GUI editors", function()
    assert.is_true(editor.is_gui({ "code", "--wait" }))
    assert.is_true(editor.is_gui({ "/usr/local/bin/subl" }))
    assert.is_true(editor.is_gui({ "nvim", "-w" }))
    assert.is_false(editor.is_gui({ "nvim" }))
    assert.is_false(editor.is_gui({ "vim", "-p" }))
  end)

  it("resolves through the login shell", function()
    local fake = helper.fake_rex({ shell_editor = "code --wait" })
    assert.equal("code --wait", editor.resolve({ SHELL = "/bin/zsh" }))
    assert.equal("/bin/zsh", fake.execs[1][1])
    assert.equal("-lic", fake.execs[1][2])
  end)

  it("hands the login shell a sh -c script, not POSIX syntax", function()
    local fake = helper.fake_rex()
    editor.resolve({ SHELL = "/usr/bin/fish" })
    assert.truthy(fake.execs[1][3]:find("^sh %-c '.*'$"))
    assert.is_nil(fake.execs[1][3]:find("^[^']*%${"))
  end)

  it("uses the marker even when the shell exits non-zero", function()
    helper.fake_rex({
      exec = function(argv)
        if argv[2] == "-lic" then
          return {
            code = 1,
            stdout = "\n@@REXED@@nvim\n",
            stderr = "",
            ok = false,
            timed_out = false,
          }
        end
      end,
    })
    assert.equal("nvim", editor.resolve({ SHELL = "/bin/zsh" }))
  end)

  it("returns nil when the shell fails", function()
    helper.fake_rex({ shell_editor = false })
    assert.is_nil(editor.resolve({ SHELL = "/bin/zsh" }))
  end)

  it("falls back to /bin/sh", function()
    local fake = helper.fake_rex()
    assert.equal("vi", editor.resolve({}))
    assert.equal("/bin/sh", fake.execs[1][1])
  end)

  it("describes editors", function()
    assert.equal("$EDITOR (code --wait)", editor.describe({ "$EDITOR" }, "code --wait"))
    assert.equal("$EDITOR (unknown)", editor.describe({ "$EDITOR" }, nil))
    assert.equal("nvim -p", editor.describe({ "nvim", "-p" }))
  end)
end)

describe("editor.ask", function()
  after_each(function()
    helper.restore()
  end)

  local function ask(opts, saved)
    local fake = helper.fake_rex(opts)
    local argv, resolved = editor.ask({ SHELL = "/bin/zsh" }, saved)
    return argv, resolved, fake
  end

  it("saves the marker for Use $EDITOR", function()
    local argv, resolved, f = ask({ answers = { "env" }, shell_editor = "nvim" })
    assert.same({ "$EDITOR" }, argv)
    assert.equal("nvim", resolved)
    assert.equal("now: nvim", f.prompts[1].items[1].detail)
    assert.equal("Obsidian: Set Up: Editor", f.prompts[1].title)
  end)

  it("shows unknown when the shell lookup fails", function()
    local _, _, f = ask({ answers = { "env" }, shell_editor = false })
    assert.equal("now: unknown", f.prompts[1].items[1].detail)
  end)

  it("typed command starts with the saved one", function()
    local argv, _, f = ask({ answers = { "type", "nvim -p" } }, { "hx" })
    assert.same({ "nvim", "-p" }, argv)
    assert.equal("hx", f.prompts[2].value)
  end)

  it("typed command starts with the resolved one when the marker is saved", function()
    local _, _, f = ask({ answers = { "type", "nvim" }, shell_editor = "vim" }, { "$EDITOR" })
    assert.equal("vim", f.prompts[2].value)
  end)

  it("asks again after an empty command", function()
    local argv = ask({ answers = { "type", "  ", "type", "vim" } })
    assert.same({ "vim" }, argv)
  end)

  it("confirms a GUI editor", function()
    local argv, _, f = ask({ answers = { "type", "code --wait", "use" } })
    assert.same({ "code", "--wait" }, argv)
    assert.equal("Opens outside Rex", f.prompts[3].title)
  end)

  it("confirms when $EDITOR is a GUI editor", function()
    local argv = ask({ answers = { "env", "use" }, shell_editor = "code --wait" })
    assert.same({ "$EDITOR" }, argv)
  end)

  it("confirms a typed $EDITOR that resolves to a GUI editor", function()
    local argv, _, f = ask({ answers = { "type", "$EDITOR", "use" }, shell_editor = "code --wait" })
    assert.same({ "$EDITOR" }, argv)
    assert.equal("Opens outside Rex", f.prompts[3].title)
  end)

  it("goes back from the GUI warning", function()
    local argv = ask({ answers = { "type", "code -w", "back", "type", "vim" } })
    assert.same({ "vim" }, argv)
  end)

  it("returns nil when cancelled at any step", function()
    local gone = { nil, "cancelled" }
    assert.is_nil((ask({ answers = { gone } })))
    assert.is_nil((ask({ answers = { "type", gone } })))
    assert.is_nil((ask({ answers = { "type", "code -w", gone } })))
  end)
end)
