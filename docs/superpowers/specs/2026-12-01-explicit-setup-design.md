# Explicit Set Up

## Why

On a second machine, Set Up's editor field was left empty. Empty meant "use `$EDITOR`
later", which was `code --wait`, so notes opened a pane that only waited on VS Code. Set
Up never showed that, because Rex's own environment has no `EDITOR`. Users should confirm
every setting, and see what each resolves to, before any action runs.

## Goals

- No action runs until the vault and the editor are both confirmed.
- The editor step shows what will actually run, and warns about GUI editors.
- The summary shows every setting, the editor included.

Non-goals: changing the daily notes, templates, or QuickAdd steps; new key bindings.
Anti-goal: blocking `setup{}` users who already set things in `init.lua`.

## Design

- **Set up means:** at least one vault and an editor (from `setup{ editor }` or saved).
  A saved file with vaults but no editor counts as not set up.
  - In a Rex app, actions start Set Up (or, when vaults come from `setup{ vaults }`, only
    the editor question). From `rex do`, they fail: `Run Obsidian: Set Up.`
- **Editor question:** a pick, not a blank field.
  - `Use $EDITOR (now: <value>)`: saved as `["$EDITOR"]`, the marker for the current
    shell fallback. The value comes from running the login shell (`$SHELL -lic`, with a
    timeout). If that fails, it shows `(now: unknown)`.
  - `Type a command…`: the field starts with the saved command, else the resolved value.
  - A GUI editor (`code`, `cursor`, `subl`, `zed`, `mate`, `mvim`, `open`, `bbedit`, or a
    `--wait`/`-w` argument) asks: notes will open outside Rex and the pane waits until
    you close the file. Use it anyway, or pick again.
- **Vault without `.obsidian`:** ask to use it anyway or pick another, instead of a log
  line.
- **Summary:** adds an Editor row.
- **Set Editor:** uses the same editor question; clearing is no longer offered.
- Opening a note: `["$EDITOR"]` uses today's `sh -c` fallback path.

## Approaches

1. Required, explicit confirmation in Set Up (chosen): fixes the cause and matches the
   request.
2. Warn only when a pane opens with a GUI editor: too late, since the pane is already
   stuck.
3. Docs only: doesn't stop it from happening again.

## Left to the builder

Exact wording, the shell timeout, and how tests fake the shell lookup.
