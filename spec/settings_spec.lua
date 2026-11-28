local helper = require("spec.helper")
local settings = require("rex-obsidian.lib.settings")

describe("settings.resolve daily", function()
  it("ignores daily-notes.json when the core plugin is off", function()
    local s = settings.resolve({
      ["core-plugins.json"] = { ["daily-notes"] = false },
      ["daily-notes.json"] = { folder = "Daily", format = "DD-MM" },
    }, {})
    assert.same(
      { folder = "", format = "YYYY-MM-DD", source = "default" },
      { folder = s.daily.folder, format = s.daily.format, source = s.daily.source }
    )
  end)

  it("reads core daily notes, defaulting empty format", function()
    local s = settings.resolve({
      ["core-plugins.json"] = { ["daily-notes"] = true },
      ["daily-notes.json"] = { folder = "Daily", format = "", template = "t/Daily" },
    }, {})
    assert.equal("Daily", s.daily.folder)
    assert.equal("YYYY-MM-DD", s.daily.format)
    assert.equal("t/Daily.md", s.daily.template)
    assert.equal("core", s.daily.source)
  end)

  it("accepts the older list form of core-plugins.json", function()
    local s = settings.resolve({
      ["core-plugins.json"] = { "daily-notes", "templates" },
      ["daily-notes.json"] = { folder = "Daily" },
      ["templates.json"] = { folder = "T" },
    }, {})
    assert.equal("core", s.daily.source)
    assert.equal("Daily", s.daily.folder)
    assert.equal("T", s.templates_folder)
    local off = settings.resolve({ ["core-plugins.json"] = { "templates" } }, {})
    assert.equal("default", off.daily.source)
  end)

  it("keeps a template that already has an extension", function()
    local s = settings.resolve({
      ["core-plugins.json"] = { ["daily-notes"] = true },
      ["daily-notes.json"] = { template = "t/Daily.md" },
    }, {})
    assert.equal("t/Daily.md", s.daily.template)
  end)

  it("treats a missing daily-notes.json as defaults when enabled", function()
    local s = settings.resolve({ ["core-plugins.json"] = { ["daily-notes"] = true } }, {})
    assert.equal("core", s.daily.source)
    assert.equal("YYYY-MM-DD", s.daily.format)
    assert.equal("", s.daily.folder)
    assert.is_nil(s.daily.template)
  end)

  it("falls back to Periodic Notes", function()
    local s = settings.resolve({
      ["community-plugins.json"] = { "periodic-notes" },
      ["plugins/periodic-notes/data.json"] = {
        daily = { enabled = true, folder = "J", format = "YYYY/MM/DD", template = "T/D" },
      },
    }, {})
    assert.equal("periodic", s.daily.source)
    assert.equal("YYYY/MM/DD", s.daily.format)
    assert.equal("J", s.daily.folder)
    assert.equal("T/D.md", s.daily.template)
  end)

  it("ignores Periodic Notes data when the plugin is not enabled", function()
    local s = settings.resolve({
      ["plugins/periodic-notes/data.json"] = { daily = { enabled = true, folder = "J" } },
    }, {})
    assert.equal("default", s.daily.source)
  end)

  it("treats daily-notes.json as enabled when core-plugins.json is absent", function()
    local s = settings.resolve({
      ["daily-notes.json"] = { folder = "Journal", format = "YYYY/MM-DD" },
    }, {})
    assert.equal("core", s.daily.source)
    assert.equal("Journal", s.daily.folder)
    assert.equal("YYYY/MM-DD", s.daily.format)
  end)

  it("treats daily-notes.json as enabled when the map lacks the key", function()
    local s = settings.resolve({
      ["core-plugins.json"] = { graph = true },
      ["daily-notes.json"] = { folder = "Journal" },
    }, {})
    assert.equal("core", s.daily.source)
  end)

  it("uses Periodic Notes when core settings are absent", function()
    local s = settings.resolve({
      ["community-plugins.json"] = { "periodic-notes" },
      ["plugins/periodic-notes/data.json"] = { daily = { enabled = true, folder = "J" } },
    }, {})
    assert.equal("periodic", s.daily.source)
  end)

  it("ignores an empty setup daily table", function()
    local s = settings.resolve(
      { ["core-plugins.json"] = { ["daily-notes"] = true } },
      { daily = {} }
    )
    assert.equal("core", s.daily.source)
  end)

  it("prefers core over Periodic Notes", function()
    local s = settings.resolve({
      ["core-plugins.json"] = { ["daily-notes"] = true },
      ["community-plugins.json"] = { "periodic-notes" },
      ["plugins/periodic-notes/data.json"] = { daily = { enabled = true, folder = "J" } },
    }, {})
    assert.equal("core", s.daily.source)
  end)

  it("lets setup override everything", function()
    local s = settings.resolve(
      { ["core-plugins.json"] = { ["daily-notes"] = true } },
      { daily = { folder = "X", quickadd = "Open Daily" } }
    )
    assert.equal("setup", s.daily.source)
    assert.equal("Open Daily", s.daily.quickadd)
    assert.equal("X", s.daily.folder)
    assert.equal("YYYY-MM-DD", s.daily.format)
  end)
end)

describe("settings.resolve templates", function()
  it("finds the templates folder from Templater when core Templates is off", function()
    local s = settings.resolve({
      ["core-plugins.json"] = { templates = false },
      ["templates.json"] = { folder = "templates", timeFormat = "LT" },
      ["community-plugins.json"] = { "templater-obsidian" },
      ["plugins/templater-obsidian/data.json"] = { templates_folder = "assets/templates" },
    }, {})
    assert.equal("assets/templates", s.templates_folder)
    assert.equal("HH:mm", s.time_format)
    assert.equal("YYYY-MM-DD", s.date_format)
    assert.is_true(s.templater)
  end)

  it("uses templates.json formats when core Templates is on", function()
    local s = settings.resolve({
      ["core-plugins.json"] = { templates = true },
      ["templates.json"] = { folder = "T", timeFormat = "LT", dateFormat = "DD/MM" },
    }, {})
    assert.equal("T", s.templates_folder)
    assert.equal("LT", s.time_format)
    assert.equal("DD/MM", s.date_format)
  end)

  it("treats templates.json as enabled when core-plugins.json is absent", function()
    local s = settings.resolve({ ["templates.json"] = { folder = "T", timeFormat = "LT" } }, {})
    assert.equal("T", s.templates_folder)
    assert.equal("LT", s.time_format)
  end)

  it("falls back to the first QuickAdd template folder", function()
    local s = settings.resolve({
      ["community-plugins.json"] = { "quickadd" },
      ["plugins/quickadd/data.json"] = { templateFolderPaths = { "Q1", "Q2" } },
    }, {})
    assert.equal("Q1", s.templates_folder)
    assert.is_true(s.quickadd)
    assert.is_false(s.templater)
  end)

  it("has no templates folder by default", function()
    assert.is_nil(settings.resolve({}, {}).templates_folder)
  end)

  it("lets setup override the templates folder", function()
    local s = settings.resolve({
      ["core-plugins.json"] = { templates = true },
      ["templates.json"] = { folder = "T" },
    }, { templates = "Mine" })
    assert.equal("Mine", s.templates_folder)
  end)
end)

describe("settings.resolve vault-root paths", function()
  it("reads '/' as the vault root and drops a leading '/'", function()
    local s = settings.resolve({
      ["core-plugins.json"] = { ["daily-notes"] = true, templates = true },
      ["daily-notes.json"] = { folder = "/", template = "/T/Daily" },
      ["templates.json"] = { folder = "/T" },
      ["app.json"] = { newFileLocation = "folder", newFileFolderPath = "/" },
    }, {})
    assert.equal("", s.daily.folder)
    assert.equal("T/Daily.md", s.daily.template)
    assert.equal("T", s.templates_folder)
    assert.equal("", s.new_file.folder)
    s = settings.resolve({
      ["core-plugins.json"] = { ["daily-notes"] = true },
      ["daily-notes.json"] = { folder = "/Daily", template = "/" },
      ["app.json"] = { newFileLocation = "folder", newFileFolderPath = "/Inbox" },
    }, {})
    assert.equal("Daily", s.daily.folder)
    assert.is_nil(s.daily.template)
    assert.equal("Inbox", s.new_file.folder)
  end)

  it("does the same for Templater, QuickAdd, and setup values", function()
    local s = settings.resolve({
      ["community-plugins.json"] = { "templater-obsidian" },
      ["plugins/templater-obsidian/data.json"] = { templates_folder = "/" },
    }, {})
    assert.is_nil(s.templates_folder)
    s = settings.resolve({
      ["community-plugins.json"] = { "quickadd" },
      ["plugins/quickadd/data.json"] = { templateFolderPaths = { "/QA" } },
    }, {})
    assert.equal("QA", s.templates_folder)
    s = settings.resolve({}, { daily = { folder = "/Journal" }, templates = "/T" })
    assert.equal("Journal", s.daily.folder)
    assert.equal("T", s.templates_folder)
  end)
end)

describe("settings.resolve app", function()
  it("reads new-file location and ignore filters", function()
    local s = settings.resolve({
      ["app.json"] = {
        newFileLocation = "folder",
        newFileFolderPath = "Inbox",
        userIgnoreFilters = { "archive/", "/^tmp/" },
      },
    }, {})
    assert.same({ location = "folder", folder = "Inbox" }, s.new_file)
    assert.same({ "archive/", "/^tmp/" }, s.ignore)
    local cur = settings.resolve({ ["app.json"] = { newFileLocation = "current" } }, {})
    assert.same({ location = "root", folder = "" }, cur.new_file)
  end)

  it("defaults with no files", function()
    local s = settings.resolve({}, {})
    assert.same({ location = "root", folder = "" }, s.new_file)
    assert.same({}, s.ignore)
    assert.is_false(s.quickadd)
    assert.is_false(s.templater)
  end)
end)

describe("settings.resolve fixture vault", function()
  local function load(name)
    local text = helper.read("spec/fixtures/vault/.obsidian/" .. name)
    return assert(helper.json.decode(text))
  end

  it("reads the fixture files", function()
    local files = {}
    for _, name in ipairs({
      "core-plugins.json",
      "templates.json",
      "app.json",
      "community-plugins.json",
      "plugins/templater-obsidian/data.json",
      "plugins/quickadd/data.json",
    }) do
      files[name] = load(name)
    end
    local s = settings.resolve(files, {})
    assert.is_true(s.quickadd)
    assert.is_true(s.templater)
    assert.equal("assets/templates", s.templates_folder)
    assert.same({ location = "folder", folder = "Inbox" }, s.new_file)
    assert.same({ "archive/", "experiments/" }, s.ignore)
  end)
end)
