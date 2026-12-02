-- Capture: append a formatted entry to the daily note or another note.
local fs = require("rex-obsidian.lib.fs")
local location = require("rex-obsidian.lib.location")
local note = require("rex-obsidian.lib.cmd.note")
local notes = require("rex-obsidian.lib.notes")
local paths = require("rex-obsidian.lib.paths")
local runtime = require("rex-obsidian.lib.runtime")
local templates = require("rex-obsidian.lib.templates")
local ui = require("rex-obsidian.lib.ui")

local M = {}

M.TASK_FORMAT = "- [ ] {{text}}"

-- spec's fields win over the validated opts.capture defaults.
local function merged(defaults, spec)
  local out = {}
  for k, v in pairs(defaults or {}) do
    out[k] = v
  end
  for k, v in pairs(spec or {}) do
    out[k] = v
  end
  return out
end

local function ask_text(ctx, args, title)
  if args.text then
    return args.text
  end
  if ui.headless(ctx) then
    error("Pass text=... to capture from the command line.", 0)
  end
  return ui.input({ title = title, placeholder = "Text to capture" })
end

-- First line through format, the rest indented under it. Never ends in a newline.
local function entry_for(text, format, now)
  local lines = {}
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do
    lines[#lines + 1] = (line:gsub("\r$", ""))
  end
  local first = templates.render_entry(format, { text = table.remove(lines, 1), now = now })
  return notes.entry_lines(first, lines)
end

-- Raises unless the target can be written to. Creates nothing.
local function check_target(run, target)
  if target == "daily" then
    local rel, err = note.check_daily(run)
    if not rel then
      error(err, 0)
    end
    return
  end
  local rel = paths.with_md(target)
  -- Appending a line would break a canvas or base file's JSON.
  if not paths.is_markdown(rel) then
    error("Capture target " .. rel .. " must be a Markdown note.", 0)
  end
  local abs, err = paths.resolve(run.vault.path, rel)
  if not abs then
    error("Capture target " .. rel .. ": " .. err, 0)
  end
  if not fs.exists(abs) and fs.icloud_placeholder(abs) then
    error(note.offloaded(rel), 0)
  end
end

-- Vault-relative target path plus a notice from creating today's note, if any.
local function target_path(run, target)
  if target == "daily" then
    local rel, err, notice = note.ensure_daily(run)
    if not rel then
      error(err, 0)
    end
    return rel, notice
  end
  return paths.with_md(target)
end

local function write(abs, entry, cfg)
  if not notes.needs_rewrite(cfg) then
    return fs.append(abs, entry)
  end
  local existing = fs.read(abs)
  local content, err = notes.insert(existing or "", entry, cfg)
  if not content then
    return nil, err
  end
  if existing then
    return fs.replace(abs, content)
  end
  return fs.create(abs, content)
end

-- spec = { target, heading, position, format } from a custom action, merged over
-- opts.capture; vault_name picks the action's vault.
function M.run(opts, ctx, args, spec, vault_name, title)
  local run = runtime.ensure(opts, ctx, vault_name)
  if not run then
    return
  end
  local cfg = merged(opts.capture, spec)
  -- An action's own target pins the place; otherwise ask.
  if not (spec and spec.target) then
    cfg.target =
      location.note(run, ctx, args, cfg.target, (title or "Obsidian: Capture") .. ": Note")
    if cfg.target == nil then
      return
    end
  end
  -- Checked before the text so typed text isn't lost to a refusal.
  check_target(run, cfg.target)
  local text = ask_text(ctx, args, title or "Obsidian: Capture")
  if text == nil then
    return
  end
  text = text:gsub("[\r\n]+$", "")
  if not text:match("%S") then
    return
  end
  local entry = entry_for(text, cfg.format, run.now)
  local rel, notice = target_path(run, cfg.target)
  local abs = paths.join(run.vault.path, rel)
  -- A typed new note holds only the entry, even when the format wants a rewrite.
  if cfg.target ~= "daily" and not fs.exists(abs) then
    local made, merr = fs.create(abs, "")
    if not made then
      error("Could not create " .. rel .. ": " .. tostring(merr), 0)
    end
  end
  local ok, err = write(abs, entry, cfg)
  if not ok then
    error("Could not write " .. rel .. ": " .. tostring(err), 0)
  end
  -- The entry is saved, so this is not a failure.
  if notice then
    rex.log("warn", "rex-obsidian: " .. notice)
    return { note = rel, notice = notice }
  end
end

function M.task(opts, ctx, args)
  return M.run(opts, ctx, args, { format = M.TASK_FORMAT }, nil, "Obsidian: Capture Task")
end

return M
