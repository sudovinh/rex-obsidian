# Actions

All actions are in the palette under the Obsidian category.

| Action | Arguments | What it does |
| --- | --- | --- |
| `obsidian_capture` Capture… | `text`, `note` | Appends a line to today's daily note, or to the note set in `capture.target`. Asks which note. |
| `obsidian_task` Capture Task… | `text`, `note` | Same, formatted `- [ ] text`. |
| `obsidian_new` New Note… | `title`, `template`, `folder` | Creates a note, optionally from a template, and opens it. Asks which folder, starting at the last one picked in this vault. |
| `obsidian_today` Today | | Opens today's daily note, creating it if missing. |
| `obsidian_daily_prev` Previous Daily Note | `date` | Opens the nearest earlier daily note, from the one in the focused pane, else today. Creates nothing. |
| `obsidian_daily_next` Next Daily Note | `date` | Same, later. Searches up to 10 years back and 1 year ahead. |
| `obsidian_find` Find Note… | | Picks a note to open. Typed text opens the note with that name or path, else creates it. |
| `obsidian_search` Search Notes… | `text` | Lists notes containing the text (any case, not a pattern) with their first matching line, and opens the pick. From `rex do`, returns the matches: up to 2000 (and 1 MB), with `total` giving the full count. |
| `obsidian_tasks` Open Tasks… | `text` | Lists open tasks (`- [ ]`) across the vault, newest note first, and opens the pick at its line. `text` filters (any case). From `rex do`, returns the tasks. |
| `obsidian_task_done` Complete Task… | `path`, `line`, `text` | Marks an open task done (`[x]`). Asks which task; from `rex do`, pass `path` and `line`, and `text` to make sure it is still the same task. |
| `obsidian_save_output` Save Pane Output… | `title`, `folder` | Saves a terminal pane's recent output as a note, without opening it. Asks which folder. |
| `obsidian_quickadd` QuickAdd… | `choice`, `value_<name>` | Runs a QuickAdd choice in Obsidian. Listed only when a vault has QuickAdd. See [QuickAdd and Templater](quickadd-templater.md). |
| `obsidian_switch` Switch Vault… | `vault` | Sets the default vault. |
| `obsidian_remove_vault` Remove Vault… | `vault` | Forgets a saved vault; its files are left alone. |
| `obsidian_editor` Set Editor… | `editor` | Sets the editor for all vaults; it can't be cleared. `editor='$EDITOR'` uses your shell's editor; empty is an error. |
| `obsidian_setup` Set Up… | | First-run setup. See [Install and setup](setup.md). |

## From the command line

Pass each answer as an argument to skip its prompt:

```sh
rex do obsidian_capture text="call Sam"
rex do obsidian_new title="Project kickoff" template=Meeting
```

From `rex do`, a missing argument is an error, not a prompt, except `folder=` and
`note=`, which fall back to the default when left out (an empty `note=` is refused).
Find and Set Up need a Rex app. New Note uses no template unless `template=` is given.

`rex do` turns values like `1.10` or `true` into numbers or booleans, so `1.10` arrives
as `1.1`. For exact text, pass JSON:

```sh
rex do obsidian_capture --args '{"text":"1.10"}'
```

## Details

- Where to save: New Note and Save Pane Output ask for a folder; Capture and Capture
  Task ask for a note. Enter takes the first item: the default, or in New Note the last
  folder picked in this vault (the default stays in the list). The lists come from the open vault and hide dot folders, the templates
  folder, and Obsidian's Excluded files. The root shows as `/`. Typing filters; a path
  that doesn't exist is created (the folder, or an empty note). `/x` means `x` in the
  vault; paths outside the vault are refused. If the list can't be read, the default is
  used. With only one choice there is no question. Large vaults show the folders
  that fit, alphabetically, or the newest notes that fit; typing reaches the
  rest. Custom actions with `new.folder` or `capture.target` never ask where
  to save. Turn the questions off with `choose_location = false`.
- New notes go to the folder set in Obsidian's "Default location for new notes" when it
  is "In the folder specified below", otherwise the vault root. Titles are cleaned of
  characters Obsidian rejects. A taken name gets ` 1`, ` 2`, ... appended.
- Captured text with several lines: the first line is formatted, the rest are indented
  under it.
- Notes open in a new pane running your editor, with the vault as the working directory.
  The pane closes when the editor exits cleanly; Rex keeps it open after a failure.
- Find lists the vault's `.md` files, skipping hidden files and folders, the templates
  folder, and Obsidian's Excluded files (regex filters are skipped). Large vaults show the
  most recent notes that fit, a few hundred; typing the exact name or path of any note
  still opens it.
- Open Tasks counts lines like `- [ ] text`, `* [ ]`, `+ [ ]`, or `1. [ ]`, indented or
  not. Other states such as `[/]`, and tasks in quotes or callouts (`> - [ ]`), are
  skipped. It skips the same folders as Find, but not code blocks, so a task inside a
  fence is listed and can be completed. Large vaults show the newest tasks that fit;
  from `rex do`, up to 2000 (and 1 MB), with `total` giving the full count. Notes open at the
  task's line in vi, vim, nvim, nano, kak, micro, and emacs; other editors open the note
  at the top.
- Complete Task changes only `[ ]` to `[x]` on that line. It refuses when the line is no
  longer an open task, or, with `text=` (the palette always checks), a different one.
- Save Pane Output uses the pane the action ran from if it is a terminal, else the
  focused pane. It saves the last `save_output.lines` lines (default 200), with the
  pane's directory when the shell reports it. The text is saved as-is, so check it for
  secrets first; vaults are often synced.
- A note offloaded to iCloud is not replaced: the action stops and asks you to download
  it in Finder first.
