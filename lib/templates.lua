-- Core Obsidian template variables. Other {{...}} text is left untouched.
local dates = require("rex-obsidian.lib.dates")

local M = {}

local DEFAULT_DATE = "YYYY-MM-DD"
local DEFAULT_TIME = "HH:mm"

local function substitute(text, vars)
  return (
    text:gsub("{{([^{}]*)}}", function(body)
      local name, fmt = body:match("^(%a+):(.*)$")
      if not name then
        name = body:match("^(%a+)$")
      end
      if not name then
        return nil
      end
      name = name:lower()
      if name == "date" or name == "time" then
        fmt = fmt or (name == "date" and vars.date_format or vars.time_format)
        return dates.format(fmt, vars.now)
      end
      if not fmt and (name == "title" or name == "text") then
        return vars[name]
      end
      return nil
    end)
  )
end

function M.render(text, vars)
  return substitute(text, {
    title = vars.title,
    now = vars.now,
    date_format = vars.date_format or DEFAULT_DATE,
    time_format = vars.time_format or DEFAULT_TIME,
  })
end

function M.render_entry(fmt, vars)
  return substitute(fmt, {
    text = vars.text,
    now = vars.now,
    date_format = DEFAULT_DATE,
    time_format = DEFAULT_TIME,
  })
end

function M.has_templater(text)
  return text:find("<%", 1, true) ~= nil
end

return M
