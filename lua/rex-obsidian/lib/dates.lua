-- moment.js-style date formatting (English only). Dates are os.date("*t") tables.
local M = {}

local MONTHS = {
  "January",
  "February",
  "March",
  "April",
  "May",
  "June",
  "July",
  "August",
  "September",
  "October",
  "November",
  "December",
}
local DAYS = { "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday" }

local LOCALIZED = {
  LT = "h:mm A",
  LTS = "h:mm:ss A",
  L = "MM/DD/YYYY",
  l = "M/D/YYYY",
  LL = "MMMM D, YYYY",
  ll = "MMM D, YYYY",
  LLL = "MMMM D, YYYY h:mm A",
  lll = "MMM D, YYYY h:mm A",
  LLLL = "dddd, MMMM D, YYYY h:mm A",
  llll = "ddd, MMM D, YYYY h:mm A",
}

local function pad(n, width)
  return string.format("%0" .. width .. "d", n)
end

local function ordinal(n)
  local last, last2 = n % 10, n % 100
  local suffix = "th"
  if last2 < 11 or last2 > 13 then
    suffix = ({ "st", "nd", "rd" })[last] or "th"
  end
  return n .. suffix
end

local function at_noon(t, days)
  return os.date("*t", os.time({ year = t.year, month = t.month, day = t.day + days, hour = 12 }))
end

-- The same time of day, n days later (earlier when negative).
function M.add_days(t, n)
  return os.date(
    "*t",
    os.time({
      year = t.year,
      month = t.month,
      day = t.day + n,
      hour = t.hour,
      min = t.min,
      sec = t.sec,
    })
  )
end

function M.now()
  return os.date("*t")
end

local function dow(t)
  return t.wday - 1 -- 0 = Sunday
end

local function iso_dow(t)
  return dow(t) == 0 and 7 or dow(t)
end

-- ISO 8601: the week belongs to the year of its Thursday.
local function iso_week(t)
  local thu = at_noon(t, 4 - iso_dow(t))
  return thu.year, math.floor((thu.yday - 1) / 7) + 1
end

-- English locale: weeks start Sunday, week 1 contains Jan 1, so a week
-- belongs to the year of its Saturday.
local function locale_week(t)
  local sat = at_noon(t, 6 - dow(t))
  return sat.year, math.floor((sat.yday - 1) / 7) + 1
end

local function hour12(t)
  return t.hour % 12 == 0 and 12 or t.hour % 12
end

local function utc_offset(t, sep)
  local z = os.date("%z", os.time(t))
  return z:sub(1, 3) .. sep .. z:sub(4, 5)
end

local TOKENS = {
  YYYY = function(t)
    return pad(t.year, 4)
  end,
  YY = function(t)
    return pad(t.year % 100, 2)
  end,
  Y = function(t)
    return tostring(t.year)
  end,
  GGGG = function(t)
    return pad((iso_week(t)), 4)
  end,
  GG = function(t)
    return pad((iso_week(t)) % 100, 2)
  end,
  gggg = function(t)
    return pad((locale_week(t)), 4)
  end,
  gg = function(t)
    return pad((locale_week(t)) % 100, 2)
  end,
  Q = function(t)
    return tostring(math.ceil(t.month / 3))
  end,
  Qo = function(t)
    return ordinal(math.ceil(t.month / 3))
  end,
  M = function(t)
    return tostring(t.month)
  end,
  Mo = function(t)
    return ordinal(t.month)
  end,
  MM = function(t)
    return pad(t.month, 2)
  end,
  MMM = function(t)
    return MONTHS[t.month]:sub(1, 3)
  end,
  MMMM = function(t)
    return MONTHS[t.month]
  end,
  D = function(t)
    return tostring(t.day)
  end,
  Do = function(t)
    return ordinal(t.day)
  end,
  DD = function(t)
    return pad(t.day, 2)
  end,
  DDD = function(t)
    return tostring(t.yday)
  end,
  DDDD = function(t)
    return pad(t.yday, 3)
  end,
  d = function(t)
    return tostring(dow(t))
  end,
  ["do"] = function(t)
    return ordinal(dow(t))
  end,
  dd = function(t)
    return DAYS[t.wday]:sub(1, 2)
  end,
  ddd = function(t)
    return DAYS[t.wday]:sub(1, 3)
  end,
  dddd = function(t)
    return DAYS[t.wday]
  end,
  E = function(t)
    return tostring(iso_dow(t))
  end,
  e = function(t)
    return tostring(dow(t))
  end,
  w = function(t)
    return tostring(select(2, locale_week(t)))
  end,
  wo = function(t)
    return ordinal(select(2, locale_week(t)))
  end,
  ww = function(t)
    return pad(select(2, locale_week(t)), 2)
  end,
  W = function(t)
    return tostring(select(2, iso_week(t)))
  end,
  Wo = function(t)
    return ordinal(select(2, iso_week(t)))
  end,
  WW = function(t)
    return pad(select(2, iso_week(t)), 2)
  end,
  H = function(t)
    return tostring(t.hour)
  end,
  HH = function(t)
    return pad(t.hour, 2)
  end,
  h = function(t)
    return tostring(hour12(t))
  end,
  hh = function(t)
    return pad(hour12(t), 2)
  end,
  k = function(t)
    return tostring(t.hour == 0 and 24 or t.hour)
  end,
  kk = function(t)
    return pad(t.hour == 0 and 24 or t.hour, 2)
  end,
  m = function(t)
    return tostring(t.min)
  end,
  mm = function(t)
    return pad(t.min, 2)
  end,
  s = function(t)
    return tostring(t.sec)
  end,
  ss = function(t)
    return pad(t.sec, 2)
  end,
  A = function(t)
    return t.hour < 12 and "AM" or "PM"
  end,
  a = function(t)
    return t.hour < 12 and "am" or "pm"
  end,
  X = function(t)
    return tostring(os.time(t))
  end,
  x = function(t)
    return tostring(os.time(t) * 1000)
  end,
  Z = function(t)
    return utc_offset(t, ":")
  end,
  ZZ = function(t)
    return utc_offset(t, "")
  end,
}

local MAX_TOKEN = 4

-- Formats t with a moment.js format string. "[text]" is literal; unknown
-- characters pass through.
function M.format(fmt, t)
  local out = {}
  local i = 1
  while i <= #fmt do
    local c = fmt:sub(i, i)
    local close = c == "[" and fmt:find("]", i + 1, true)
    if close then
      out[#out + 1] = fmt:sub(i + 1, close - 1)
      i = close + 1
    else
      local matched
      for len = MAX_TOKEN, 1, -1 do
        local tok = fmt:sub(i, i + len - 1)
        if #tok == len and (LOCALIZED[tok] or TOKENS[tok]) then
          matched = tok
          break
        end
      end
      if matched then
        out[#out + 1] = LOCALIZED[matched] and M.format(LOCALIZED[matched], t) or TOKENS[matched](t)
        i = i + #matched
      else
        out[#out + 1] = c
        i = i + 1
      end
    end
  end
  return table.concat(out)
end

return M
