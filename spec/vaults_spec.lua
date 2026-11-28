local vaults = require("rex-obsidian.lib.vaults")

describe("vaults.locations", function()
  it("starts with the macOS path on Darwin", function()
    local l = vaults.locations({ HOME = "/h" }, "Darwin")
    assert.equal("/h/Library/Application Support/obsidian/obsidian.json", l[1])
  end)

  it("lists XDG, Flatpak and Snap on Linux", function()
    local l = vaults.locations({ HOME = "/h" }, "Linux")
    assert.same({
      "/h/.config/obsidian/obsidian.json",
      "/h/.var/app/md.obsidian.Obsidian/config/obsidian/obsidian.json",
      "/h/snap/obsidian/current/.config/obsidian/obsidian.json",
    }, l)
  end)

  it("lets XDG_CONFIG_HOME replace ~/.config", function()
    local l = vaults.locations({ HOME = "/h", XDG_CONFIG_HOME = "/x" }, "FreeBSD")
    assert.equal("/x/obsidian/obsidian.json", l[1])
  end)
end)

describe("vaults.parse", function()
  it("names vaults by folder and sorts by name", function()
    local list = vaults.parse({
      vaults = { b = { path = "/h/Zed/" }, abc = { path = "/h/My Vault" } },
    })
    assert.same({
      { id = "abc", name = "My Vault", path = "/h/My Vault" },
      { id = "b", name = "Zed", path = "/h/Zed" },
    }, list)
  end)

  it("tolerates missing or malformed input", function()
    assert.same({}, vaults.parse({}))
    assert.same({}, vaults.parse({ vaults = { x = {} } }))
  end)
end)

describe("vaults.id_for", function()
  local list = { { id = "abc", name = "V", path = "/h/V" } }
  it("matches a path ignoring a trailing slash", function()
    assert.equal("abc", vaults.id_for(list, "/h/V/"))
  end)
  it("returns nil for an unknown path", function()
    assert.is_nil(vaults.id_for(list, "/h/other"))
  end)
end)
