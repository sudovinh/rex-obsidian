local dates = require("rex-obsidian.lib.dates")

local function t(y, m, d, h, mi, s)
  return os.date(
    "*t",
    os.time({ year = y, month = m, day = d, hour = h or 12, min = mi or 0, sec = s or 0 })
  )
end

local fri = t(2026, 11, 27, 14, 5, 9)

describe("dates", function()
  it("formats common tokens", function()
    assert.equal("2026-11-27", dates.format("YYYY-MM-DD", fri))
    assert.equal("Friday, November 27th 2026", dates.format("dddd, MMMM Do YYYY", fri))
    assert.equal("Fri Nov 27 26", dates.format("ddd MMM D YY", fri))
    assert.equal("14:05:09", dates.format("HH:mm:ss", fri))
    assert.equal("2:05 PM", dates.format("h:mm A", fri))
    assert.equal("2:05 pm", dates.format("h:mm a", fri))
  end)

  it("formats localized tokens in English", function()
    assert.equal("2:05 PM", dates.format("LT", fri))
    assert.equal("2:05:09 PM", dates.format("LTS", fri))
    assert.equal("11/27/2026", dates.format("L", fri))
    assert.equal("November 27, 2026", dates.format("LL", fri))
    assert.equal("November 27, 2026 2:05 PM", dates.format("LLL", fri))
    assert.equal("Friday, November 27, 2026 2:05 PM", dates.format("LLLL", fri))
  end)

  it("formats day of year, quarter, ordinals", function()
    assert.equal("331 4 4th 11th 27th", dates.format("DDDD Q Qo Mo Do", fri))
  end)

  it("keeps escapes and non-token letters literal", function()
    assert.equal("2026-11-27T14:05", dates.format("YYYY-MM-DD[T]HH:mm", fri))
    assert.equal("2026-11-27T14:05", dates.format("YYYY-MM-DDTHH:mm", fri))
    assert.equal("Week of 2026", dates.format("[Week of] YYYY", fri))
  end)

  it("computes ISO and locale weeks across the year boundary", function()
    assert.equal("2026-W48", dates.format("GGGG-[W]WW", fri))
    assert.equal("2026-W53", dates.format("GGGG-[W]WW", t(2026, 12, 31)))
    assert.equal("2026-W53", dates.format("GGGG-[W]WW", t(2027, 1, 1)))
    assert.equal("2026-W53", dates.format("GGGG-[W]WW", t(2027, 1, 3)))
    assert.equal("2026-48", dates.format("gggg-ww", fri))
    assert.equal("2027-01", dates.format("gggg-ww", t(2026, 12, 31)))
    assert.equal("2027-02", dates.format("gggg-ww", t(2027, 1, 3)))
  end)
end)
