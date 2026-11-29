# Install and setup

## Install

The plugin runs on the machine running your Rex server, usually your own computer, so
the vault must be on that machine. macOS, Linux, and FreeBSD servers are supported.
Sessions on other Rex servers are not handled.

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

The `pcall` keeps the rest of `init.lua` loading if the plugin is missing, for example
on a machine where you haven't cloned it yet. Any folder under the config directory
works: for `~/.config/rex/plugins/rex-obsidian`, require `"plugins.rex-obsidian"`.
Update with `git pull`.

### With Amber

With [Amber](https://github.com/rawnly/amber), add the plugin to your spec and install
it. `opts` takes the [options](configuration.md):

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

## Set Up

**Obsidian: Set Up…** asks for:

1. A vault. Vaults Obsidian knows about are listed. You can also type a folder path; it
   must be absolute or start with `~`. A folder without `.obsidian` is accepted with a
   warning in the Rex log.
2. The editor command, such as `nvim`. The field starts with the saved editor, else
   empty. Empty means `$VISUAL`, then `$EDITOR`, then `vi`, whatever they are when a
   note opens.
3. Daily note settings, only when the vault has neither core Daily Notes nor Periodic
   Notes turned on and `setup{ daily }` is not set. Pick the defaults (vault root,
   `YYYY-MM-DD`), a folder and format, or a QuickAdd choice that makes the note.

It then shows a summary and saves. In a Rex app, Capture, Capture Task, New Note, Today,
Find, Save Pane Output, QuickAdd, and Switch Vault start Set Up when no vault is saved.
From `rex do` they fail instead, most with `No vault is configured. Run Obsidian: Set Up.`

Daily settings entered here stay with that vault, even if you later turn on Daily Notes
in Obsidian. Run Set Up on the vault again to change them.

## Vaults and the state file

Set Up saves to `rex-obsidian.json` beside your Rex `init.lua` (the directory of
`$REX_CONFIG`, else `$XDG_CONFIG_HOME/rex`, else `~/.config/rex`). Paths under your home
folder are saved as `~/...`, so the file works on another machine with the same layout.

- Each vault is named after its folder; a taken name gets ` 2`, ` 3`, ... The vault you
  set up becomes the default.
- Set Up on a new folder adds a vault. On a saved folder it updates that vault.
- **Switch Vault…** sets the default. **Remove Vault…** forgets a vault and leaves its
  files alone; if it was the default, the first remaining vault becomes the default.
- To move a vault, remove it and run Set Up on the new folder.
- **Set Editor…** changes the editor for all vaults; an empty answer clears it.

`setup{ vaults = ... }` in `init.lua` replaces the saved vaults; Set Up, Switch Vault,
and Remove Vault then refuse to run. `setup{ editor = ... }` makes Set Editor refuse.

## If the actions don't appear

A reload hides load errors. Run your config as a script to see them:

```sh
rex do ~/.config/rex/init.lua --action obsidian_switch
```

Load errors print first. If there are none, Switch Vault runs and stops with its own
error, such as asking for `vault=`, without changing anything.
