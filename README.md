# rex-obsidian

[![CI](https://github.com/sudovinh/rex-obsidian/actions/workflows/ci.yml/badge.svg)](https://github.com/sudovinh/rex-obsidian/actions/workflows/ci.yml)

Create and open Obsidian notes from the Rex command palette.

It reads and writes the Markdown files in your vault directly, so Obsidian does not need
to be running. Only QuickAdd and Templater need Obsidian.

![Capturing, opening today's note, and creating and finding a note from the Rex palette](assets/demo.gif)

## Install

Requires a macOS, Linux, or FreeBSD Rex server. The plugin runs on the server, so the
vault must be on that machine.

### With git

Clone into your Rex config directory:

```sh
git clone https://github.com/sudovinh/rex-obsidian ~/.config/rex/rex-obsidian
```

Add this to `~/.config/rex/init.lua`, then run `rex config reload`:

```lua
local ok, obsidian = pcall(require, "rex-obsidian")
if ok then
  obsidian.setup({})
else
  rex.log("error", "rex-obsidian: " .. tostring(obsidian))
end
```

Any folder under the config directory works. For `~/.config/rex/plugins/rex-obsidian`,
require `"plugins.rex-obsidian"`. Update with `git pull`.

### With Amber

With [Amber](https://github.com/rawnly/amber), add the plugin to your spec and install it:

```lua
amber.setup({
  plugins = {
    { "sudovinh/rex-obsidian", version = "^0.1.0", opts = {} },
  },
})
```

```sh
amber install sudovinh/rex-obsidian
```

`opts` is the table described under [Options](#options).

### If the actions don't appear

Run your config as a script. It prints load errors that a reload hides:

```sh
rex do ~/.config/rex/init.lua --action obsidian_switch
```

Load errors print first. Switch Vault then stops with its own error without changing
anything.

## First run

Run **Obsidian: Set Up…** from the palette. Any other action starts it when no vault is
set. It asks for:

1. A vault. Vaults Obsidian knows about are listed; you can also type a folder path.
2. The editor command, such as `nvim`. The field starts with the saved editor, else
   empty; leave it empty to use `$VISUAL`, then `$EDITOR`, then `vi`, whatever they are
   set to when a note opens. Change it later with Set Editor.
3. Daily note settings, only if the vault has neither core Daily Notes nor Periodic
   Notes turned on.

It then shows a summary and saves to `rex-obsidian.json` beside your Rex `init.lua`
(the directory of `$REX_CONFIG`, else `$XDG_CONFIG_HOME/rex`, else `~/.config/rex`).
The vault you pick becomes the default and is named after its folder; if that name is
taken, ` 2`, ` 3`, ... is added. Switch Vault lists vaults by these names. Running Set Up
again adds another vault; Remove Vault forgets one, leaving its files alone. To move a
vault, remove it and run Set Up on the new folder. Paths under your home folder are saved
as `~/...`, so the file also works on another machine with the same layout.

Daily settings entered here are saved for that vault and keep applying, even if you later
turn on Daily Notes in Obsidian. Run Set Up again on the vault to update them.

If `setup{ vaults = ... }` is set, the state file's vaults are ignored and Set Up, Switch
Vault, and Remove Vault refuse to run. Likewise, `setup{ editor = ... }` makes Set Editor
refuse.

## Actions

All are in the palette under the Obsidian category. Except in Set Up and Find, each
prompt can be skipped by passing its answer as an argument, for example
`rex do obsidian_capture text="call Sam"`. From `rex do`, a missing argument is an error,
not a prompt, so Find and Set Up only run from a Rex app.

| Action | Arguments | What it does |
| --- | --- | --- |
| `obsidian_capture` Capture… | `text` | Appends a line to the capture target (today's daily note by default). |
| `obsidian_task` Capture Task… | `text` | Same, formatted `- [ ] text`. |
| `obsidian_new` New Note… | `title`, `template` | Creates a note, optionally from a template, and opens it. |
| `obsidian_today` Today | | Opens today's daily note, creating it if missing. |
| `obsidian_find` Find Note… | | Picks a note to open. Typed text opens the note with that name or path, else creates it. Needs a Rex app. |
| `obsidian_save_output` Save Pane Output… | `title` | Saves the last lines of the focused terminal pane as a note. Does not open it. |
| `obsidian_quickadd` QuickAdd… | `choice`, `value_<name>` | Runs a QuickAdd choice in Obsidian. |
| `obsidian_switch` Switch Vault… | `vault` | Sets the default vault. From the command line, `vault=<name>` is required. |
| `obsidian_remove_vault` Remove Vault… | `vault` | Forgets a saved vault; its files are left alone. If it was the default, the first remaining vault becomes the default. From the command line, `vault=<name>` is required. |
| `obsidian_editor` Set Editor… | `editor` | Sets the editor for all vaults; empty clears it. From the command line, `editor=<command>` is required. |
| `obsidian_setup` Set Up… | | First-run setup. Needs a Rex app. |

Notes:

- New notes go where Obsidian's "Default location for new notes" says. Titles are cleaned
  of characters Obsidian rejects. An existing name gets ` 1`, ` 2`, ... appended.
- Captured text with several lines: the first line is formatted, the rest are indented
  under it.
- From the command line, New Note uses no template unless `template=` is given.
- Save Pane Output uses the pane the action ran from if it is a terminal, else the
  focused pane. It saves the last `save_output.lines` lines (default 200), with the
  pane's directory when the shell reports it. The text is saved as-is, so check it for
  secrets first; vaults are often synced.
- Notes open in a new pane running your editor, with the vault as the working directory.
  The pane closes when the editor exits cleanly; Rex keeps it open after a failure.
- Find lists the vault's `.md` files, skipping hidden files and folders, the templates
  folder, and Obsidian's Excluded files.
- A note offloaded to iCloud is not replaced: the action stops and asks you to download
  it in Finder first.
- If the vault folder is missing, actions fail with `Vault not found at <path> on this
  machine`.

## Options

All are optional.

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
  quickadd  = true,
  actions = {},
}
```

- `vaults`: list of `{ name, path }`; the first is the default. Overrides Set Up.
- `editor`: the command and its arguments as a list; the note path is added last.
  Default: the one saved by Set Up, else `$VISUAL`, then `$EDITOR`, then `vi`, through
  your interactive shell.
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
- `quickadd`: `false` removes the QuickAdd action even when the vault has QuickAdd.
  Custom `quickadd` actions stay and fail with "QuickAdd is turned off in setup{}".
- `actions`: custom actions, see below.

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
- `quickadd` is a choice name.

Custom actions appear in the palette under Obsidian. From `rex do`, capture actions take
`text`, new-note actions take `title` and `template`, and QuickAdd actions take
`value_<name>`.

## QuickAdd and Templater

QuickAdd choices run in Obsidian. Rex opens an `obsidian://quickadd` link, so Obsidian
must be installed on the machine running the Rex server and list the vault, and on Linux
`DISPLAY` or `WAYLAND_DISPLAY` must be set. Otherwise QuickAdd actions fail with
"QuickAdd needs Obsidian on this machine".

Rex shows the choice picker (Multi choices open a nested list) and asks for named values
such as `{{VALUE:project}}`, which it passes to QuickAdd as `value-project`. QuickAdd asks
for everything else in Obsidian, including unnamed `{{VALUE}}` and suggesters.

From the command line, pass values as `value_<name>=...`, quoting names with spaces:

```sh
rex do obsidian_quickadd choice="Capture Task" value_project=Rex 'value_due date=Friday'
```

`rex do` turns values like `1.10` or `true` into numbers or booleans, so `1.10` arrives
as `1.1`. To pass exact text, use JSON:

```sh
rex do obsidian_quickadd --args '{"choice":"Capture Task","value_name":"1.10"}'
```

Templater code (`<% ... %>`) is never written into a note. A template that contains it
creates the note empty and shows a message. When Capture creates today's note this way,
it still writes the entry and only logs the message. To use a Templater template, make a
QuickAdd choice for it and add a `quickadd` custom action. For daily notes made by
Templater or QuickAdd, set `daily.quickadd` to the choice name, plus `daily.folder` and
`daily.format` so capture can find the note. Capture refuses to create that note itself;
run Today first.

## AI agents

`skills/rex-obsidian/SKILL.md` teaches coding agents such as Claude Code to capture and
create notes with `rex do`. Link it into your agent's skills folder, for example:

```sh
ln -s ~/.config/rex/rex-obsidian/skills/rex-obsidian ~/.claude/skills/rex-obsidian
```

## Suggested key bindings

The plugin sets none. Add them to `init.lua` after `setup{}` and change the keys to suit
your config:

```lua
rex.bind("cmd+shift+o", "obsidian_capture")
rex.bind("cmd+shift+t", "obsidian_today")
rex.bind("cmd+shift+f", "obsidian_find")
```

## Limitations

- Windows servers are not supported.
- The vault must be on the machine running the Rex server. Sessions from other servers
  are not handled.
- Dates use English names and the Rex server's local time zone.
- There is no success message after capture or save; Rex has no notice API yet.
- Templater templates need Obsidian (see above).
- QuickAdd value names containing a comma can't be filled from Rex.
- Find lists the most recent notes that fit in one list, a few hundred in large vaults.
  Typing the exact name or path of any note still opens it.
- Not yet checked in a running Rex: that the palette passes the pane it was opened from,
  and that the new note pane keeps focus after the palette closes.

## Development

Needs Lua 5.1, busted, luacheck, dkjson, and stylua.

```sh
make check   # luacheck, stylua --check, busted
make fmt     # stylua
```

To try actions without reloading Rex, write a script that loads this checkout and run
one action from it:

```lua
-- try.lua
package.path = "/path/to/rex-obsidian/lua/?.lua;/path/to/rex-obsidian/lua/?/init.lua;" .. package.path
require("rex-obsidian").setup{ vaults = { { name = "test", path = "/path/to/a/copy" } } }
```

```sh
rex do ./try.lua --action obsidian_capture text=hello
```

Use a copy of a vault, not your real one.

The code lives in `lua/rex-obsidian/`, the layout Amber loads. The root `init.lua` only
adds `lua/` to `package.path` for plain clones.

To release, set `M.version` in `lua/rex-obsidian/init.lua`, add its `CHANGELOG.md`
section, then push a `vX.Y.Z` tag. CI checks the two match and publishes the release.

## License

MIT
