# Configuration

Pass options to `setup{}` (or Amber's `opts`). All are optional.

```lua
require("rex-obsidian").setup{
  vaults  = { { name = "notes", path = "~/Notes" } },
  editor  = { "nvim" },
  open_in = "float",
  float   = { 0.1, 0.1, 0.8, 0.8 },
  capture = {
    target   = "daily",
    heading  = nil,
    position = "end",
    format   = "- {{time}} {{text}}",
  },
  daily     = { folder = nil, format = nil, template = nil, quickadd = nil },
  templates = nil,
  save_output = { lines = 200, folder = nil },
  choose_location = true,
  quickadd  = true,
  actions = {},
}
```

- `vaults`: list of `{ name, path }`; the first is the default. Replaces the vaults saved
  by Set Up.
- `editor`: the command and its arguments as a list; the note path is added last.
  Default: the one saved by Set Up, which can be "Use $EDITOR": `$VISUAL`, then
  `$EDITOR`, then `vi`, through your login shell, each time a note opens. An editor is
  required; without one, actions ask for Set Up. `editor = { "$EDITOR" }` uses the
  shell's `$VISUAL`/`$EDITOR` without prompting.
- `open_in`: `"float"`, `"split"` (to the right), or `"tab"`.
- `float`: `{ x, y, w, h }` as fractions of the window.
- `capture.target`: `"daily"` or a vault-relative path to a Markdown note; `.md` is added
  when there is no extension. Canvas and base files are refused.
- `capture.heading`: a heading such as `"## Log"`. Entries go at the end of that section;
  the heading is added at the end of the note if missing.
- `capture.position`: `"end"`, or `"start"` (after frontmatter, or right after the
  heading).
- `capture.format`: must contain `{{text}}`. Also `{{time}}`, `{{date}}`, `{{date:FMT}}`,
  `{{time:FMT}}`.
- `daily`: replaces the vault's daily note settings as a whole; unset fields take the
  defaults below, not Obsidian's. `format` is a moment.js format; a `/` in it makes
  subfolders. `template` is a vault path. In the daily template, `{{date}}`,
  `{{yesterday}}`, and `{{tomorrow}}` use `format`; `{{date:FMT}}`, `{{time}}`, and
  `{{title}}` work as in other templates. `quickadd` names a QuickAdd choice that Today
  runs instead.
- `templates`: templates folder. Default: core Templates, then Templater, then QuickAdd.
- `save_output.lines`: how many lines to save. `save_output.folder`: where to save them;
  default is the new-note location.
- `choose_location`: `false` stops New Note, Save Pane Output, Capture, and Capture
  Task from asking where to save; they use their defaults. Default `true`. `folder=` and
  `note=` are ignored by custom actions that pin `new.folder` or `capture.target`.
- `quickadd`: `false` removes the QuickAdd action. Otherwise it is listed only when a
  configured vault has the QuickAdd plugin turned on; Set Up and Remove Vault reload
  Rex's config when that changes. Turning QuickAdd on in Obsidian needs a
  `rex config reload`. Custom `quickadd` actions always stay, and fail with
  "QuickAdd is turned off in setup{}" when it is `false`.
- `actions`: [custom actions](#custom-actions).

Without `daily`, settings come from core Daily Notes if on, then Periodic Notes, then the
vault root with `YYYY-MM-DD`. Vault settings are read on every run, so changes in Obsidian
need no reload.

Invalid options are logged to the Rex server log and replaced by the default. They never
stop `init.lua` from loading.

## Custom actions

Each entry needs `name` (`[a-z0-9_]+`, not starting with `obsidian_`), `title`, and one
of `capture`, `new`, or `quickadd`. `vault` picks a vault by name; without it the default
vault is used.

```lua
actions = {
  {
    name = "work_log",
    title = "Capture to Work Log",
    capture = { target = "Work/Log.md", heading = "## Log" },
  },
  {
    name = "meeting",
    title = "New Meeting Note",
    new = { folder = "Meetings", template = "Meeting" },
  },
  { name = "task", title = "Capture Task", quickadd = "Capture Task" },
}
```

- `capture` takes the same fields as the `capture` option; unset ones come from it.
- `new` takes `folder` and `template` (a name in the templates folder or a vault path).
  With `template` set, the action ignores a `template=` argument. Actions with
  `folder` or `capture.target` set never ask where to save.
- `quickadd` is a choice name.

Custom actions appear in the palette under Obsidian. From `rex do`, capture actions take
`text` and `note`, new-note actions take `title`, `template`, and `folder`, and QuickAdd
actions take `value_<name>`.
