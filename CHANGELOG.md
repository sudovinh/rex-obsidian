# Changelog

## 0.1.8 - 2026-12-17

- Open Tasks… lists open `- [ ]` tasks across the vault and opens the pick at its line
  in editors that take `+LINE`. From `rex do`, it returns the tasks.
- Complete Task… marks an open task done; `rex do` takes `path=`, `line=`, and `text=`,
  which refuses if that line now holds a different task.
- Nix flake: `nix develop` for the dev tools, `nix flake check` for the checks, and
  `nix build` for the plugin files.

## 0.1.7 - 2026-12-03

- Install docs: a prompt to paste into a coding agent, `AGENTS.md` with install, update,
  and uninstall steps, a check that the actions loaded, and how to find the config
  directory.
- `install.sh` installs or updates the plugin in one line; `uninstall.sh` removes it.
- The agent skill installs as a Claude Code plugin:
  `/plugin install rex-obsidian --marketplace sudovinh/rex-obsidian`.
- Docs: install with lazy.rex.

## 0.1.6 - 2026-12-03

- New Note and Save Pane Output ask for a folder; Capture and Capture Task ask for a
  note. The default is listed first, except as below.
- `folder=` and `note=` arguments pick the location from `rex do`.
- `setup{ choose_location = false }` turns the questions off.
- New Note lists the last folder picked in this vault first; the default stays listed.
- The note list stays within its size cap and says when it's cut short.
- An empty `note=` is refused.
- Previous / Next Daily Note open the nearest existing daily note.
- Search Notes… finds notes containing some text.
- Panes opened by the plugin are labelled with the vault and note path.
- QuickAdd… is listed only when a configured vault has the QuickAdd plugin turned on.
  Set Up and Remove Vault reload Rex's config when that changes.

## 0.1.5 - 2026-12-01

- Set Up and actions require a confirmed editor; installs without a saved one get Set Up
  once.
- The editor question offers "Use $EDITOR" (shows what it resolves to) or a typed command,
  and warns about GUI editors that open notes outside Rex.
- Folders without `.obsidian` ask before use.
- The Set Up summary shows the editor.
- Set Editor no longer clears the editor; `editor='$EDITOR'` picks the shell fallback.
- `rex do` actions fail until Set Up runs once on installs with no saved editor.
- Set Up asks daily settings again for vaults without Daily Notes.
- A state file saved with "Use $EDITOR" (`["$EDITOR"]`) breaks note opening on 0.1.4 and
  older if the file is shared across machines.

## 0.1.4 - 2026-11-28

- Remove Vault forgets a saved vault.
- Vault paths under your home folder are saved as `~/...`.
- A state file with repeated vault names keeps every vault, renaming the repeats.
- Notes reached through symlinks stay symlinks on macOS 12 and older.

## 0.1.3 - 2026-11-28

- Agent skill in `skills/rex-obsidian/` so coding agents can capture and create notes.

## 0.1.2 - 2026-11-28

- Set Editor changes the saved editor without running Set Up again.
- Set Up starts the editor field with the saved editor.

## 0.1.1 - 2026-11-28

- Fix Set Up, Capture, and New Note failing in Rex: saving rejected Rex's file modes, and
  the "No template" choice had an empty id.

## 0.1.0 - 2026-11-28

- Capture a line or a task into today's daily note or any note.
- New Note, Today, and Find Note, opened in your editor in a float, split, or tab.
- Save the focused terminal pane's recent output as a note.
- Run QuickAdd choices in Obsidian, with named values asked in Rex.
- Switch Vault and a Set Up flow that needs no Lua.
- Custom capture, new-note, and QuickAdd actions from `setup{}`.
- Reads Daily Notes, Templates, Periodic Notes, Templater, and QuickAdd settings from
  the vault.
- `require("rex-obsidian").version` reports the plugin version.
- Installs with git into any folder under the Rex config directory, or with Amber.
