# rex-obsidian

[![CI](https://github.com/sudovinh/rex-obsidian/actions/workflows/ci.yml/badge.svg)](https://github.com/sudovinh/rex-obsidian/actions/workflows/ci.yml)

Obsidian notes from the Rex command palette. Capture a thought into today's daily note,
start a note from a template, or open any note in your editor, without leaving Rex.

It edits your vault's Markdown files directly, so Obsidian doesn't need to be running.

![Capturing to a note and today's note, stepping through daily notes, creating a note in the last-used folder, then searching and finding notes from the Rex palette](assets/demo.gif)

## Install

The plugin runs where your Rex server runs, usually your own computer, so the vault must
be on that machine. macOS, Linux, and FreeBSD are supported.

Paste this into your coding agent:

```text
Install rex-obsidian for me in Rex.
Read the section "Install it for a user" in
https://raw.githubusercontent.com/sudovinh/rex-obsidian/main/AGENTS.md
and follow it. Run rex config check. Then ask me before you reload my config.
```

Or install it yourself in one line:

```sh
curl -fsSL https://raw.githubusercontent.com/sudovinh/rex-obsidian/main/install.sh | sh
```

This clones the latest release beside your `init.lua`, adds a setup block, checks the
config, and reloads Rex. Run it again to update. To remove it, run the same line with
`uninstall.sh`.

To install by hand, clone into your config directory: the folder of the path
`rex config check` prints after `path:`, `~/.config/rex` by default.

```sh
git clone https://github.com/sudovinh/rex-obsidian ~/.config/rex/rex-obsidian
```

Add this to `init.lua`, then run `rex config reload`:

```lua
local ok, obsidian = pcall(require, "rex-obsidian")
if ok then
  obsidian.setup({})
else
  rex.log("error", "rex-obsidian: " .. tostring(obsidian))
end
```

With [Amber](https://github.com/rawnly/amber), add
`{ "sudovinh/rex-obsidian", version = "^0.1.0", opts = {} }` to your plugins instead.
With [lazy.rex](https://github.com/TaterDoge/lazy.rex), add
`{ "sudovinh/rex-obsidian", opts = {} }` to your spec.
Check it loaded with `rex actions | grep obsidian_`; it should list the actions.
Nothing listed? See [Install and setup](docs/setup.md#if-the-actions-dont-appear).

With Nix, `nix build github:sudovinh/rex-obsidian` gives you the plugin files under
`share/rex/rex-obsidian`, and `nix develop` gives you the dev tools; see
[Development](docs/development.md).

## First run

Run **Obsidian: Set Up…** from the palette. It asks for your vault, the editor to open
notes in (your `$EDITOR` or a command such as `nvim`; required), and where daily notes go
if Obsidian's Daily Notes is off.

## Try it

Run **Obsidian: Capture…** and type a line. It lands in today's daily note. Run
**Obsidian: Today** to open that note, or **Obsidian: Find Note…** to open any note.

The plugin sets no key bindings. To add some, put these in `init.lua` after the setup
block:

```lua
rex.bind("cmd+shift+o", "obsidian_capture")
rex.bind("cmd+shift+t", "obsidian_today")
rex.bind("cmd+shift+f", "obsidian_find")
```

## Actions

| Action | What it does |
| --- | --- |
| Capture… | Adds a line to today's daily note, or a note you pick. |
| Capture Task… | Adds a `- [ ] task` to today's daily note, or a note you pick. |
| New Note… | Creates a note in a folder you pick, optionally from a template, and opens it. |
| Today | Opens today's daily note, creating it if needed. |
| Previous / Next Daily Note | Opens the nearest earlier or later daily note. |
| Find Note… | Opens any note; typing a new name creates it. |
| Search Notes… | Finds notes containing some text and opens the one you pick. |
| Open Tasks… | Lists open `- [ ]` tasks across the vault and opens the pick at its line. |
| Complete Task… | Marks an open task done (`[x]`). |
| Save Pane Output… | Saves a terminal pane's recent output as a note in a folder you pick. |
| QuickAdd… | Runs a QuickAdd choice in Obsidian (needs Obsidian). |

Switch Vault…, Remove Vault…, and Set Editor… manage vaults and the editor. Most actions
also run from the command line, such as `rex do obsidian_capture text="call Sam"`.

## Docs

- [Install and setup](docs/setup.md): Amber, Set Up, vaults, and missing actions.
- [Actions](docs/actions.md): arguments, the command line, and how each action behaves.
- [Configuration](docs/configuration.md): `setup{}` options and custom actions.
- [QuickAdd and Templater](docs/quickadd-templater.md): running choices and templates.
- [Development](docs/development.md): tests, trying changes, and releasing.
- [Agent skill](skills/rex-obsidian/SKILL.md): lets coding agents such as Claude Code
  capture and create notes. In Claude Code, install it with
  `/plugin install rex-obsidian --marketplace sudovinh/rex-obsidian` (older versions:
  `/plugin marketplace add sudovinh/rex-obsidian`, then
  `/plugin install rex-obsidian@rex-obsidian`). For other agents,
  link the folder into the agent's skills folder.

## Limitations

- Windows servers are not supported.
- Dates use English names and the Rex server's time zone.
- Capture shows no confirmation; Rex has no notification API yet.
- QuickAdd and Templater templates need Obsidian installed on the same machine.

## License

MIT
