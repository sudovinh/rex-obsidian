# New Note remembers the last folder

## Why

New Note's folder list always starts at Obsidian's default folder. Users who file several
notes into the same folder pick it again each time. Remembering the last folder makes
Enter do the right thing.

## Goals

- New Note lists the last folder picked in this vault first and preselects it.
- Works for any vault, including vaults set in `setup{ vaults }`.

Non-goals: Save Pane Output or Capture remembering (asked: New Note only).
Anti-goal: `rex do` scripts changing what the palette defaults to, or scripts behaving
differently depending on past palette use.

## Design

- **Storage:** the state file gets `last_folders`, a map from vault path (`~` form, as
  vault paths are saved) to a vault-relative folder (`""` is the root). One map covers
  saved vaults and `setup{ vaults }` vaults. Other state keys are kept as today.
- **Remember:** after New Note creates a note in a folder chosen in the list (picked or
  typed). Not when the folder came from `folder=`, from a pinned custom action
  `new.folder`, from `rex do` without `folder=`, or with `choose_location = false`.
- **Use:** the last folder is item 1, preselected, detail `last used`. Obsidian's default
  stays in the list with detail `default`. Same folder: one item, detail `default`.
- **Missing:** a remembered folder that no longer exists is ignored; the next remember
  overwrites it.
- **`rex do`:** without `folder=`, Obsidian's default as today.
- **Per vault:** each vault path has its own entry.

## Approaches

1. Top-level `last_folders` map keyed by vault path (chosen): one mechanism for saved and
   `setup{ vaults }` vaults.
2. A field on each saved vault entry: needs a second path for `setup{ vaults }` vaults.
3. A separate file: one more file to find and keep in sync.

## Left to the builder

Exact wording, and how `location.folder` takes the extra "last used" item.
