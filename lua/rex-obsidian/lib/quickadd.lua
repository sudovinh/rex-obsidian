-- QuickAdd choice parsing and obsidian://quickadd URI building. Pure: Rex never runs
-- QuickAdd itself, it hands choices to Obsidian.
local M = {}

local function build(list)
  local out = {}
  if type(list) ~= "table" then
    return out
  end
  for _, raw in ipairs(list) do
    if type(raw) == "table" and type(raw.name) == "string" then
      local choice = {
        name = raw.name,
        type = type(raw.type) == "string" and raw.type or nil,
        raw = raw,
      }
      if choice.type == "Multi" then
        choice.choices = build(raw.choices)
      end
      out[#out + 1] = choice
    end
  end
  return out
end

-- Top-level choices of a decoded QuickAdd data.json; Multi keeps nested choices.
function M.choices(data)
  return build(type(data) == "table" and data.choices or nil)
end

-- Depth-first, first match.
function M.find(tree, name)
  for _, choice in ipairs(tree) do
    if choice.name == name then
      return choice
    end
    if choice.choices then
      local found = M.find(choice.choices, name)
      if found then
        return found
      end
    end
  end
  return nil
end

local function count_names(tree, counts, order)
  for _, choice in ipairs(tree) do
    if not counts[choice.name] then
      counts[choice.name] = 0
      order[#order + 1] = choice.name
    end
    counts[choice.name] = counts[choice.name] + 1
    if choice.choices then
      count_names(choice.choices, counts, order)
    end
  end
end

-- Names used by more than one choice anywhere in the tree, in first-seen order.
function M.duplicates(tree)
  local counts, order, out = {}, {}, {}
  count_names(tree, counts, order)
  for _, name in ipairs(order) do
    if counts[name] > 1 then
      out[#out + 1] = name
    end
  end
  return out
end

local function field(t, ...)
  for _, key in ipairs({ ... }) do
    if type(t) ~= "table" then
      return nil
    end
    t = t[key]
  end
  return type(t) == "string" and t or nil
end

local function scan(text, seen, out)
  for body in text:gmatch("{{([^{}]*)}}") do
    local rest = body:match("^[Vv][Aa][Ll][Uu][Ee]:(.*)$")
    if rest then
      local name = (rest:match("^([^|]*)") or ""):match("^%s*(.-)%s*$")
      if name ~= "" and not name:find(",", 1, true) and not seen[name] then
        seen[name] = true
        out[#out + 1] = name
      end
    end
  end
end

-- Named {{VALUE:name}} tokens a Template or Capture choice can be given up front.
function M.named_values(choice)
  local out = {}
  if type(choice) ~= "table" or (choice.type ~= "Template" and choice.type ~= "Capture") then
    return out
  end
  local raw, seen = choice.raw, {}
  for _, text in ipairs({
    field(raw, "captureTo") or "",
    field(raw, "fileNameFormat", "format") or "",
    field(raw, "format", "format") or "",
  }) do
    scan(text, seen, out)
  end
  return out
end

-- Keeps RFC 3986 unreserved characters, everything else becomes %XX.
function M.urlencode(s)
  return (s:gsub("[^%w%-%._~]", function(c)
    return string.format("%%%02X", c:byte())
  end))
end

function M.uri(vault, choice_name, values)
  local parts = { "vault=" .. M.urlencode(vault), "choice=" .. M.urlencode(choice_name) }
  for _, kv in ipairs(values or {}) do
    parts[#parts + 1] = "value-" .. M.urlencode(kv[1]) .. "=" .. M.urlencode(kv[2])
  end
  return "obsidian://quickadd?" .. table.concat(parts, "&")
end

return M
