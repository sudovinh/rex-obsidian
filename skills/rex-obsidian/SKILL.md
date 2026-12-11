---
name: rex-obsidian
description: Obsidian notes through Rex. Use when capturing a note, task, or log line into Obsidian, listing or completing open tasks, creating or opening a vault note, or saving terminal output as a note.
---

# rex-obsidian

The rex-obsidian plugin adds `obsidian_*` actions to Rex. Run them with `rex do`; each
one reads and writes the vault's Markdown files on the machine running the Rex server.

## Run an action

Pass every answer as an argument. From `rex do`, a missing argument is an error, never a
prompt.

| Goal | Command |
| --- | --- |
| Add a line to today's daily note | `rex do obsidian_capture text="Call Sam about the lease"` |
| Add a task | `rex do obsidian_task text="Review the Q3 reading list"` |
| Create a note and open it | `rex do obsidian_new title="Project kickoff"`, plus `template=Meeting` for a template |
| Open today's daily note | `rex do obsidian_today` |
| Open the daily note before/after a date | `rex do obsidian_daily_prev date=2026-12-01` (or `obsidian_daily_next`) |
| Find notes containing text | `rex do obsidian_search text="lease"` returns `{ matches = { path, line, text }, total }` |
| List open tasks (`- [ ]`) | `rex do obsidian_tasks`, plus `text="lease"` to filter; returns `{ tasks = { path, line, text }, total }` |
| Mark a task done | `rex do obsidian_task_done path="Work/Log.md" line=12 text="call Sam"`, with all three from `obsidian_tasks` |
| Save a terminal pane's recent output as a note | `rex do obsidian_save_output title="Build log"` |
| Run a QuickAdd choice in Obsidian | `rex do obsidian_quickadd choice="Capture Task" value_project=Rex` |
| Set the default vault | `rex do obsidian_switch vault=<name>` |
| Forget a saved vault (files stay) | `rex do obsidian_remove_vault vault=<name>` |
| Set the editor notes open in | `rex do obsidian_editor editor="nvim"` |

Users can add custom actions in `setup{ actions = ... }`; `rex actions` lists every
registered `obsidian_*` and custom name. Custom capture actions take `text` and `note`,
new-note actions take `title`, `template`, and `folder`, QuickAdd actions take
`value_<name>`.

## Gotchas

- Add `folder=` (`obsidian_new`, `obsidian_save_output`) or `note=` (`obsidian_capture`,
  `obsidian_task`) to pick where to save, as a vault-relative path; a missing folder or
  note is created. Without it, the default is used.
- `obsidian_new` and `obsidian_today` open an editor pane in the user's Rex window. Run
  them when the user wants the note in front of them; to only write, use capture.
- `obsidian_save_output` saves the pane it runs from when that is a terminal, else the
  focused pane, so run from your own pane it may save your own output. It writes the
  text as-is into a vault that is often synced; check for secrets first.
- `obsidian_tasks` and `obsidian_search` return at most 2000 results (and 1 MB of text),
  newest notes first; `total` is the full count. Narrow with `text=` when it is larger.
  No open tasks gives `{ tasks = {}, total = 0 }`, not an error.
- Always pass `text=` to `obsidian_task_done`: it then refuses if the note changed and
  that line holds another task. List the tasks again for fresh line numbers.
- `rex do` turns `true`, `1.10`, or `1e3` into booleans and numbers. For exact text,
  pass JSON: `rex do obsidian_capture --args '{"text":"1.10"}'`.
- Actions need a vault and an editor. `No vault is configured. Run Obsidian: Set Up.` or
  `No editor is set. Run Obsidian: Set Up.` (`... Set Editor.` when vaults come from
  `setup{ vaults }`) means setup is pending. Set Up and Find Note need the Rex app; ask
  the user to run **Obsidian: Set Up…** from the palette.
- Exit status 0 means the action worked; an error prints its message and exits non-zero.

## Read notes

Read the Markdown files directly. Saved vault paths are in `rex-obsidian.json` beside the
user's Rex `init.lua` (usually `~/.config/rex/`); `default` names the active vault. Paths
under home start with `~/`; expand it before reading. A
vault set in `setup{ vaults = ... }` in `init.lua` takes precedence over that file.
