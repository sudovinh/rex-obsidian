local tpl = require("rex-obsidian.lib.templates")

local now = os.date("*t", os.time({ year = 2026, month = 11, day = 27, hour = 9, min = 3 }))
local daily = { title = "2026-11-27", now = now, date_format = "YYYY-MM-DD", time_format = "HH:mm" }

describe("templates", function()
  it("renders core variables case-insensitively", function()
    assert.equal(
      "# 2026-11-27 09:03 2026-11-27",
      tpl.render("# {{title}} {{TIME}} {{Date}}", daily)
    )
    assert.equal("Friday 2026", tpl.render("{{date:dddd}} {{time:YYYY}}", daily))
  end)

  it("uses the given formats for date and time", function()
    local v = { title = "x", now = now, date_format = "DD/MM", time_format = "LT" }
    assert.equal("27/11 9:03 AM", tpl.render("{{date}} {{time}}", v))
  end)

  it("renders daily templates with the daily format", function()
    local v = { title = "27 Nov", now = now, daily_format = "DD MMM", date_format = "YYYY" }
    assert.equal(
      "27 Nov | 26 Nov | 28 Nov | 2026 | 09:03",
      tpl.render("{{date}} | {{yesterday}} | {{Tomorrow}} | {{date:YYYY}} | {{time}}", v)
    )
  end)

  it("crosses month and year ends for yesterday and tomorrow", function()
    local eve = os.date("*t", os.time({ year = 2026, month = 12, day = 31, hour = 23, min = 59 }))
    assert.equal(
      "2026-12-30 2027-01-01",
      tpl.render("{{yesterday}} {{tomorrow}}", { now = eve, daily_format = "YYYY-MM-DD" })
    )
  end)

  it("leaves yesterday and tomorrow alone outside daily notes", function()
    assert.equal("{{yesterday}} {{tomorrow}}", tpl.render("{{yesterday}} {{tomorrow}}", daily))
  end)

  it("leaves unknown braces and spaced names alone", function()
    assert.equal("{{foo}} {{ date }} {{VALUE}}", tpl.render("{{foo}} {{ date }} {{VALUE}}", daily))
  end)

  it("detects Templater", function()
    assert.is_true(tpl.has_templater("<% tp.date.now() %>"))
    assert.is_false(tpl.has_templater("plain {{date}}"))
  end)

  it("renders capture entries", function()
    assert.equal(
      "- 09:03 hello",
      tpl.render_entry("- {{time}} {{text}}", { text = "hello", now = now })
    )
    assert.equal(
      "- [ ] buy milk",
      tpl.render_entry("- [ ] {{text}}", { text = "buy milk", now = now })
    )
  end)

  it("keeps percent signs in text", function()
    assert.equal("50% done", tpl.render_entry("{{text}}", { text = "50% done", now = now }))
  end)
end)
