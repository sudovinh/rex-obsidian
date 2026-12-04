# Install and setup

## Install

The plugin runs on the machine running your Rex server, usually your own computer, so
the vault must be on that machine. macOS, Linux, and FreeBSD servers are supported.
Sessions on other Rex servers are not handled.

The commands below use `~/.config/rex`, the default. Your config directory is the folder
of the path `rex config check` prints after `path:` (it differs when `REX_CONFIG` or
`XDG_CONFIG_HOME` is set).

To have a coding agent install it, point it at [AGENTS.md](../AGENTS.md).

### One line

```sh
curl -fsSL https://raw.githubusercontent.com/sudovinh/rex-obsidian/main/install.sh | sh
```

The script needs `git`. It:

- Finds `init.lua` from `rex config check` (else `$REX_CONFIG`, `$XDG_CONFIG_HOME/rex`,
  `~/.config/rex`) and stops if it already has errors.
- Clones the latest release tag into `rex-obsidian/` beside `init.lua`. If that folder
  is already a clone, it updates it: a detached clone moves to the newest tag, a clone on
  a branch gets `git pull --ff-only`. It stops on local changes or a folder that isn't a
  rex-obsidian clone.
- Backs up `init.lua` to `init.lua.bak.<time>`, then appends the setup block between
  `-- rex-obsidian:begin` and `-- rex-obsidian:end`. It skips this if `init.lua` already
  requires `rex-obsidian`, and stops if it loads the plugin from another folder, Amber, or lazy.rex.
- Runs `rex config check` and confirms the plugin's actions loaded. On failure it restores
  `init.lua` and the clone and exits non-zero. Otherwise it runs `rex config reload`.

Pass options after `sh -s --`, e.g. `... | sh -s -- --no-reload`. `--yes` skips the
question; with no terminal it assumes yes.

To remove it:

```sh
curl -fsSL https://raw.githubusercontent.com/sudovinh/rex-obsidian/main/uninstall.sh | sh
```

It removes the marked block (backing up `init.lua` first) and the clone, then checks
and reloads. It asks before deleting `rex-obsidian.json` (saved vaults and editor);
`--yes` keeps it, `--purge` deletes it. It stops, changing nothing, if `init.lua` loads
the plugin outside the marked block, the markers are damaged, or the config still needs
the clone. It never touches your vault.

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

Check the actions loaded:

```sh
rex actions | grep obsidian_
```

It lists `obsidian_setup` and the other actions. Nothing listed? See
[If the actions don't appear](#if-the-actions-dont-appear).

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

### With lazy.rex

With [lazy.rex](https://github.com/TaterDoge/lazy.rex), add the plugin to your spec.
lazy.rex clones it on the next config load and calls `setup(opts)`. Keep `opts` (even
`{}`); without it, `setup` isn't called and no actions appear:

```lua
require("lazy").setup({
  spec = {
    { "sudovinh/rex-obsidian", opts = {} },
  },
})
```

lazy.rex has no version pinning; run **Lazy: Update Plugins** to pull the latest.

## Set Up

**Obsidian: Set Up…** asks for:

1. A vault. Vaults Obsidian knows about are listed. You can also type a folder path; it
   must be absolute or start with `~`. A folder without `.obsidian` asks "Use it anyway"
   or "Pick another folder".
2. The editor, which is required. Pick "Use $EDITOR", which shows what your login shell's
   `$VISUAL`, then `$EDITOR`, then `vi` currently resolves to and follows it each time a
   note opens, or "Type a command…", such as `nvim`. That field starts with the saved
   editor, else what `$EDITOR` resolves to. The command is split on spaces with no
   quoting, so a path with spaces needs a wrapper script or symlink.
   GUI editors (`code`, `cursor`, `subl`, `zed`, `mate`, `mvim`, `open`, `bbedit`, or any
   command with `--wait` or `-w`) ask you to confirm: notes open in another app and the
   pane waits until you close the file. "Pick another editor" returns to the editor pick.
3. Daily note settings, only when the vault has neither core Daily Notes nor Periodic
   Notes turned on and `setup{ daily }` is not set. Pick the defaults (vault root,
   `YYYY-MM-DD`), a folder and format, or a QuickAdd choice that makes the note.

It then shows a summary, including the editor, and saves. Actions need a vault and an
editor. In a Rex app, Capture, Capture Task, New Note, Today, Find, Save Pane Output,
QuickAdd, and Switch Vault start Set Up when either is missing. Installs that saved no
editor get Set Up once; with `setup{ vaults }` they only get the editor question. From
`rex do` they fail instead, most with `No vault is configured. Run Obsidian: Set Up.` or
`No editor is set. Run Obsidian: Set Up.` (`... Set Editor.` with `setup{ vaults }`).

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
- **Set Editor…** changes the editor for all vaults. It can't be cleared; `editor='$EDITOR'`
  (single quotes, so your shell leaves it alone) from the command line picks your shell's
  editor, and an empty `editor=` is an error.
- New Note saves the last folder picked in its list under `last_folders`, per vault.
  `folder=` and `rex do` don't change it.

`setup{ vaults = ... }` in `init.lua` replaces the saved vaults; Set Up, Switch Vault,
and Remove Vault then refuse to run. `setup{ editor = ... }` makes Set Editor refuse.

## If the actions don't appear

A reload hides load errors. Run your config as a script to see them:

```sh
rex do ~/.config/rex/init.lua --action obsidian_switch
```

Load errors print first. If there are none, Switch Vault runs and stops with its own
error, such as asking for `vault=`, without changing anything.
