-- rex-obsidian: Obsidian notes from Rex. Call setup{} from your Rex init.lua.
local capture = require("rex-obsidian.lib.cmd.capture")
local config = require("rex-obsidian.lib.config")
local daily = require("rex-obsidian.lib.cmd.daily")
local editor_cmd = require("rex-obsidian.lib.cmd.editor")
local find = require("rex-obsidian.lib.cmd.find")
local note = require("rex-obsidian.lib.cmd.note")
local output = require("rex-obsidian.lib.cmd.output")
local quickadd_cmd = require("rex-obsidian.lib.cmd.quickadd")
local remove = require("rex-obsidian.lib.cmd.remove")
local search = require("rex-obsidian.lib.cmd.search")
local setup_cmd = require("rex-obsidian.lib.cmd.setup")
local switch = require("rex-obsidian.lib.cmd.switch")
local tasks = require("rex-obsidian.lib.cmd.tasks")

local M = {}

M.version = "0.1.7"

local CATEGORY = "Obsidian"
local TEXT = { text = "string?", note = "string?" }
local DAY = { date = "string?" }
local NEW = { title = "string?", template = "string?", folder = "string?" }
-- No listed properties: Rex's KEY=VALUE parser then passes choice and any
-- value_<name> through, typed by how each value is written.
local QUICKADD = { type = "object" }

local function log(level, msg)
  rex.log(level, "rex-obsidian: " .. msg)
end

local function builtins(cfg)
  return {
    {
      "obsidian_capture",
      "Obsidian: Capture…",
      TEXT,
      function(ctx, args)
        return capture.run(cfg, ctx, args)
      end,
    },
    {
      "obsidian_task",
      "Obsidian: Capture Task…",
      TEXT,
      function(ctx, args)
        return capture.task(cfg, ctx, args)
      end,
    },
    {
      "obsidian_new",
      "Obsidian: New Note…",
      NEW,
      function(ctx, args)
        return note.new(cfg, ctx, args)
      end,
    },
    {
      "obsidian_today",
      "Obsidian: Today",
      nil,
      function(ctx)
        return note.today(cfg, ctx)
      end,
    },
    {
      "obsidian_daily_prev",
      "Obsidian: Previous Daily Note",
      DAY,
      function(ctx, args)
        return daily.step(cfg, ctx, args, -1)
      end,
    },
    {
      "obsidian_daily_next",
      "Obsidian: Next Daily Note",
      DAY,
      function(ctx, args)
        return daily.step(cfg, ctx, args, 1)
      end,
    },
    {
      "obsidian_find",
      "Obsidian: Find Note…",
      nil,
      function(ctx)
        return find.run(cfg, ctx)
      end,
    },
    {
      "obsidian_search",
      "Obsidian: Search Notes…",
      { text = "string?" },
      function(ctx, args)
        return search.run(cfg, ctx, args)
      end,
    },
    {
      "obsidian_tasks",
      "Obsidian: Open Tasks…",
      { text = "string?" },
      function(ctx, args)
        return tasks.open(cfg, ctx, args)
      end,
    },
    {
      "obsidian_task_done",
      "Obsidian: Complete Task…",
      { path = "string?", line = "integer?", text = "string?" },
      function(ctx, args)
        return tasks.done(cfg, ctx, args)
      end,
    },
    {
      "obsidian_save_output",
      "Obsidian: Save Pane Output…",
      { title = "string?", folder = "string?" },
      function(ctx, args)
        return output.run(cfg, ctx, args)
      end,
    },
    {
      "obsidian_quickadd",
      "Obsidian: QuickAdd…",
      QUICKADD,
      function(ctx, args)
        return quickadd_cmd.run(cfg, ctx, args)
      end,
    },
    {
      "obsidian_switch",
      "Obsidian: Switch Vault…",
      { vault = "string?" },
      function(ctx, args)
        return switch.run(cfg, ctx, args)
      end,
    },
    {
      "obsidian_remove_vault",
      "Obsidian: Remove Vault…",
      { vault = "string?" },
      function(ctx, args)
        return remove.run(cfg, ctx, args)
      end,
    },
    {
      "obsidian_editor",
      "Obsidian: Set Editor…",
      { editor = "string?" },
      function(ctx, args)
        return editor_cmd.run(cfg, ctx, args)
      end,
    },
    {
      "obsidian_setup",
      "Obsidian: Set Up…",
      nil,
      function(ctx)
        return setup_cmd.run(cfg, ctx)
      end,
    },
  }
end

-- args and run for one validated custom action.
local function custom(cfg, a)
  if a.capture then
    return TEXT,
      function(ctx, args)
        return capture.run(cfg, ctx, args, a.capture, a.vault, a.title)
      end
  elseif a.new then
    return NEW, function(ctx, args)
      return note.new(cfg, ctx, args, a.new, a.vault)
    end
  end
  return QUICKADD,
    function(ctx, args)
      return quickadd_cmd.run_named(cfg, ctx, a.quickadd, a.vault, args)
    end
end

local function register(name, title, args, run, cfg)
  rex.action({
    name = name,
    title = title,
    category = CATEGORY,
    args = args,
    run = function(ctx, given)
      -- Set Up and Remove Vault set this; cleared first so a failed run can't leave it.
      setup_cmd.vaults_changed = false
      local result = run(ctx or {}, given or {})
      if cfg and setup_cmd.vaults_changed then
        setup_cmd.vaults_changed = false
        quickadd_cmd.refresh(cfg)
      end
      return result
    end,
  })
end

-- Validates opts (problems are logged, never raised) and registers every action.
function M.setup(opts)
  local cfg = config.validate(opts, log)
  -- Rex can't hide an action later, so QuickAdd shows only if a vault has it now.
  quickadd_cmd.shown = cfg.quickadd ~= false and quickadd_cmd.available(cfg)
  setup_cmd.vaults_changed = false
  for _, b in ipairs(builtins(cfg)) do
    if b[1] ~= "obsidian_quickadd" or quickadd_cmd.shown then
      register(b[1], b[2], b[3], b[4], cfg)
    end
  end
  for _, a in ipairs(cfg.actions) do
    local args, run = custom(cfg, a)
    register(a.name, a.title, args, run, cfg)
  end
end

return M
