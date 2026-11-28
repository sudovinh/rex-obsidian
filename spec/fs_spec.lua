-- luacheck: globals rex
local helper = require("spec.helper")

describe("fs", function()
  local fs, fake, dir

  before_each(function()
    fake = helper.fake_rex()
    fs = require("rex-obsidian.lib.fs")
    dir = helper.tmpdir()
  end)

  after_each(function()
    helper.restore()
  end)

  local function inode(path)
    local darwin = rex.exec({ "uname", "-s" }).stdout:match("^Darwin")
    local argv = darwin and { "stat", "-f", "%i", path } or { "stat", "-c", "%i", path }
    return rex.exec(argv).stdout
  end

  describe("append", function()
    it("creates a missing file and folder", function()
      local path = dir .. "/a b/Café.md"
      assert.is_true(fs.append(path, "- x"))
      assert.equals("- x\n", helper.read(path))
    end)

    it("adds a newline first when the file lacks one", function()
      local path = dir .. "/n.md"
      helper.write(path, "text")
      assert.is_true(fs.append(path, "- x"))
      assert.equals("text\n- x\n", helper.read(path))
    end)

    it("keeps CRLF", function()
      local path = dir .. "/n.md"
      helper.write(path, "x\r\ny")
      assert.is_true(fs.append(path, "- x"))
      assert.equals("x\r\ny\r\n- x\r\n", helper.read(path))
    end)

    it("keeps the inode", function()
      local path = dir .. "/n.md"
      helper.write(path, "text\n")
      local before = inode(path)
      assert.is_true(fs.append(path, "- x"))
      assert.equals(before, inode(path))
      assert.is_truthy(before:match("%d+"))
    end)
  end)

  local function mode(path)
    local darwin = rex.exec({ "uname", "-s" }).stdout:match("^Darwin")
    local argv = darwin and { "stat", "-f", "%Lp", path } or { "stat", "-c", "%a", path }
    return (rex.exec(argv).stdout:gsub("%s+$", ""))
  end

  describe("replace", function()
    it("keeps the note's permissions", function()
      local path = dir .. "/n.md"
      helper.write(path, "old")
      rex.exec({ "chmod", "600", path })
      assert.is_true(fs.replace(path, "new"))
      assert.equals("new", helper.read(path))
      assert.equals("600", mode(path))
    end)

    it("refuses a read-only note", function()
      local path = dir .. "/n.md"
      helper.write(path, "old")
      rex.exec({ "chmod", "444", path })
      local ok, err = fs.replace(path, "new")
      assert.is_nil(ok)
      assert.equals("n.md can't be written: Permission denied", err)
      assert.equals("old", helper.read(path))
      assert.is_nil(rex.exec({ "ls", "-a", dir }).stdout:match("rex%-obsidian"))
    end)

    it("writes new content and leaves no temp file", function()
      local path = dir .. "/n.md"
      helper.write(path, "old")
      assert.is_true(fs.replace(path, "new"))
      assert.equals("new", helper.read(path))
      local ls = rex.exec({ "ls", "-a", dir })
      assert.is_nil(ls.stdout:match("rex%-obsidian"))
    end)

    it("fails without touching the target when the folder is missing", function()
      local ok, err = fs.replace(dir .. "/gone/n.md", "new")
      assert.is_nil(ok)
      assert.is_string(err)
    end)
  end)

  describe("replace failures and links", function()
    it("leaves a non-empty directory target alone and removes the temp", function()
      local target = dir .. "/Note.md"
      helper.write(target .. "/inner.txt", "x")
      local ok, err = fs.replace(target, "new")
      assert.is_nil(ok)
      assert.is_string(err)
      assert.equals("x", helper.read(target .. "/inner.txt"))
      assert.is_nil(rex.exec({ "ls", "-a", dir }).stdout:match("rex%-obsidian"))
    end)

    it("keeps a symlinked note a symlink", function()
      helper.write(dir .. "/real.md", "old")
      rex.exec({ "ln", "-s", dir .. "/real.md", dir .. "/link.md" })
      assert.is_true(fs.replace(dir .. "/link.md", "new"))
      assert.equals("new", helper.read(dir .. "/real.md"))
      assert.equals("new", helper.read(dir .. "/link.md"))
      assert.is_true(rex.exec({ "test", "-L", dir .. "/link.md" }).ok)
    end)

    it("follows relative symlink chains without realpath, as on macOS 12", function()
      helper.fake_rex({
        exec = function(argv)
          if argv[1] == "realpath" then
            return { code = 127, ok = false, stdout = "", stderr = "realpath: not found" }
          end
        end,
      })
      helper.write(dir .. "/real.md", "old")
      rex.exec({ "mkdir", "-p", dir .. "/sub" })
      rex.exec({ "ln", "-s", "../real.md", dir .. "/sub/mid.md" })
      rex.exec({ "ln", "-s", "sub/mid.md", dir .. "/link.md" })
      assert.is_true(fs.replace(dir .. "/link.md", "new"))
      assert.equals("new", helper.read(dir .. "/real.md"))
      assert.is_true(rex.exec({ "test", "-L", dir .. "/link.md" }).ok)
      assert.is_true(rex.exec({ "test", "-L", dir .. "/sub/mid.md" }).ok)
    end)

    it("resolves .. in a link from the folder's real location without realpath", function()
      helper.fake_rex({
        exec = function(argv)
          if argv[1] == "realpath" then
            return { code = 127, ok = false, stdout = "", stderr = "realpath: not found" }
          end
        end,
      })
      rex.exec({ "mkdir", "-p", dir .. "/disk/Notes", dir .. "/disk/shared" })
      helper.write(dir .. "/disk/shared/real.md", "old")
      rex.exec({ "ln", "-s", "disk/Notes", dir .. "/Notes" })
      rex.exec({ "ln", "-s", "../shared/real.md", dir .. "/disk/Notes/link.md" })
      assert.is_true(fs.replace(dir .. "/Notes/link.md", "new"))
      assert.equals("new", helper.read(dir .. "/disk/shared/real.md"))
      assert.is_false(fs.exists(dir .. "/shared/real.md"))
      assert.is_true(rex.exec({ "test", "-L", dir .. "/disk/Notes/link.md" }).ok)
    end)

    it("writes a new note when realpath is missing", function()
      helper.fake_rex({
        exec = function(argv)
          if argv[1] == "realpath" then
            return { code = 127, ok = false, stdout = "", stderr = "realpath: not found" }
          end
        end,
      })
      assert.is_true(fs.replace(dir .. "/fresh.md", "x"))
      assert.equals("x", helper.read(dir .. "/fresh.md"))
    end)
  end)

  describe("temp names", function()
    it("seeds the random generator on first use, not at load", function()
      local seed = stub(math, "randomseed")
      package.loaded["rex-obsidian.lib.fs"] = nil
      local fresh = require("rex-obsidian.lib.fs")
      assert.stub(seed).was_not_called()
      assert.is_true(fresh.replace(dir .. "/a.md", "a"))
      assert.is_true(fresh.replace(dir .. "/b.md", "b"))
      assert.stub(seed).was_called(1)
      seed:revert()
      package.loaded["rex-obsidian.lib.fs"] = fs
    end)
  end)

  describe("create", function()
    it("refuses to overwrite", function()
      local path = dir .. "/sub/Note.md"
      helper.write(path, "keep")
      local ok, err = fs.create(path, "new")
      assert.is_nil(ok)
      assert.equals("Note.md already exists", err)
      assert.equals("keep", helper.read(path))
    end)

    it("fills an empty file that appeared meanwhile", function()
      local path = dir .. "/Note.md"
      helper.write(path, "")
      assert.is_true(fs.create(path, "hi"))
      assert.equals("hi", helper.read(path))
    end)

    it("creates parents and the file", function()
      local path = dir .. "/x/y/Note.md"
      assert.is_true(fs.create(path, "hi"))
      assert.equals("hi", helper.read(path))
    end)
  end)

  describe("queries", function()
    it("detects an iCloud placeholder", function()
      helper.write(dir .. "/.Note.md.icloud", "")
      assert.is_true(fs.icloud_placeholder(dir .. "/Note.md"))
      assert.is_false(fs.icloud_placeholder(dir .. "/Other.md"))
    end)

    it("reads, checks existence and directories", function()
      helper.write(dir .. "/f.md", "abc")
      assert.equals("abc", fs.read(dir .. "/f.md"))
      assert.is_nil(fs.read(dir .. "/nope.md"))
      assert.is_true(fs.exists(dir .. "/f.md"))
      assert.is_false(fs.exists(dir .. "/nope.md"))
      assert.is_true(fs.is_dir(dir))
      assert.is_false(fs.is_dir(dir .. "/f.md"))
    end)

    it("reads JSON and logs bad JSON", function()
      helper.write(dir .. "/a.json", '{"a":1}')
      helper.write(dir .. "/b.json", "{nope")
      assert.equals(1, fs.read_json(dir .. "/a.json").a)
      assert.is_nil(fs.read_json(dir .. "/b.json"))
      assert.equals(1, #fake.logs)
      assert.equals("rex-obsidian: ", fake.logs[1].msg:sub(1, 14))
    end)
  end)

  describe("exec", function()
    it("returns the result", function()
      assert.equals("hi\n", fs.exec({ "echo", "hi" }, 5).stdout)
    end)

    it("reports a timeout", function()
      helper.fake_rex({
        exec = function()
          return { code = -1, stdout = "", stderr = "", ok = false, timed_out = true }
        end,
      })
      local res, err = fs.exec({ "find", "." }, 20)
      assert.is_nil(res)
      assert.equals("find timed out", err)
    end)

    it("reports a command that never ran", function()
      helper.fake_rex({
        exec = function()
          return nil, "no such program"
        end,
      })
      local res, err = fs.exec({ "nope" }, 5)
      assert.is_nil(res)
      assert.equals("no such program", err)
    end)

    it("passes the timeout to rex.exec", function()
      local got
      helper.fake_rex({
        exec = function(_, o)
          got = o
          return { code = 0, stdout = "", stderr = "", ok = true, timed_out = false }
        end,
      })
      fs.exec({ "true" }, 7)
      assert.equals(7, got.timeout)
    end)
  end)
end)
