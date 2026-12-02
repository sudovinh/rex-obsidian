# New Note Remembers the Last Folder Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** New Note lists the last folder picked in this vault first, preselected.

**Architecture:** The state file gains `last_folders` (vault path to folder). `location.folder` takes an optional `last` folder and reports whether the answer came from the list. `note.new` passes the stored folder and saves the new one when the user chose it in the list.

**Tech Stack:** Lua 5.1/LuaJIT, Rex plugin API, busted, luacheck, stylua.

**Spec:** `docs/superpowers/specs/2026-12-02-remember-folder-design.md`

## Global Constraints

- `last_folders` maps a vault path, written in `~` form like saved vault paths (`paths.collapse` / `paths.expand`), to a vault-relative folder. `""` is the root.
- Remember only when the folder was chosen in the list, picked or typed. Never remember from `folder=`, from a pinned `new.folder`, from `rex do` without `folder=`, or when `choose_location = false`.
- The last folder is item 1 with detail `last used`. Obsidian's default stays in the list with detail `default`. When both are the same folder, list it once with detail `default`.
- A remembered folder that isn't a directory (`fs.is_dir`) is ignored.
- `rex do` without `folder=` still uses Obsidian's default.
- Checks: `nix --extra-experimental-features 'nix-command flakes' shell nixpkgs#lua51Packages.busted nixpkgs#luajitPackages.luacheck nixpkgs#stylua -c sh -c 'make check && stylua --check .'`. Also run under GNU find: add `nixpkgs#findutils` to the shell and run `busted`.
- Commit messages are under 6 lines with no attribution. Docs are terse.

## Review Focus

1. A state file with a malformed `last_folders` (not a table, or non-string values) loads without error, and the bad entries are dropped. The test is in Task 1.
2. The vault is the root folder `""`. When the last folder is the root, `/` is item 1 with detail `last used`. The test is in Task 1.
3. Two vaults each keep their own entry, and saving one doesn't drop the other. The test is in Task 2.
4. A `setup{ vaults }` vault is remembered, even with no saved vaults. The test is in Task 2.
5. Other state keys (vaults, default, editor, unknown keys) survive the save. The test is in Task 2.

---

### Task 1: State field and the "last used" item

**Files:**
- Modify: `lua/rex-obsidian/lib/config.lua` (decode/encode `last_folders`, add it to `STATE_KEYS`)
- Modify: `lua/rex-obsidian/lib/location.lua` (`M.folder`)
- Test: `spec/config_spec.lua`, `spec/location_spec.lua`

**Interfaces:**
- Produces:
  - The decoded state has a `last_folders` table, always present (possibly empty): absolute vault path to folder string. `encode_state(state, home)` writes keys collapsed under `home`, and leaves the field out when the table is empty.
  - `location.folder(run, ctx, args, default, title, last) -> rel | nil, asked`. `asked` is `true` only when the answer came from the pick (an item or typed text).

- [ ] **Step 1: Write failing tests**
  - `config_spec`:
    - `"round-trips last_folders with ~ keys"`: decoding `{ version = 1, last_folders = { ["~/v"] = "a/b" } }` with home `/h` gives `last_folders["/h/v"] == "a/b"`. Encoding it back gives `["~/v"] = "a/b"`.
    - `"drops malformed last_folders"`: `last_folders = "x"` gives `{}`, and `{ ["~/v"] = 3 }` gives `{}`.
  - `location_spec`:
    - `"lists the last folder first"`: with default `"a"` and last `"b [x]"`, ids are `{ "b [x]", "a", "/" }`, and the details are `"last used"` then `"default"`.
    - `"lists one item when last equals default"`: the item has detail `default`, and the id appears once.
    - `"lists the root as last used"`: with last `""` and default `"a"`, item 1 is `/` with detail `last used`.
    - `"ignores a last folder that is gone"`: with last `"nope"`, item 1 is the default.
    - `"reports asked only for picks"`: a pick returns `("a", true)`. `folder=a` returns `("a", false)` or `("a", nil)`. Headless returns the default without `asked`.

- [ ] **Step 2: Run and confirm failure.**

- [ ] **Step 3: Implement**
  - Keep the existing order after the lead items: root, then folders alphabetically.
  - Byte and count caps still apply, and lead items are always kept.

- [ ] **Step 4: Run both suites, and confirm they pass.**

- [ ] **Step 5: Commit**: `git commit -m "Remember-folder state and last-used item"`

### Task 2: New Note uses and saves the last folder

**Files:**
- Modify: `lua/rex-obsidian/lib/cmd/note.lua` (`M.new`), docs (`docs/actions.md` New Note row, `docs/setup.md` or `docs/configuration.md` where the state file is described, `CHANGELOG.md` Unreleased)
- Test: `spec/cmd_note_spec.lua`

**Interfaces:**
- Consumes: `run.state.last_folders`, `location.folder(..., last) -> rel, asked`, `setup.save(env, state)` (`lib/cmd/setup.lua`).

- [ ] **Step 1: Write failing tests** (`cmd_note_spec`)
  - `"remembers the folder picked in the list"`: pick folder `Inbox`. The state file then has `last_folders["~/…vault"] == "Inbox"` (compare after decoding). A second New Note shows `Inbox` first with detail `last used`.
  - `"does not remember folder= or rex do"`: neither path writes `last_folders`.
  - `"keeps other state and other vaults"`: start from a state with two vaults, an editor, an unknown key, and an existing entry for vault B. Pick in vault A. B's entry and the other keys remain.
  - `"remembers for setup{ vaults }"`: with `opts.vaults` and no state file, a pick writes `last_folders`.
  - `"pinned folder neither uses nor saves"`.

- [ ] **Step 2: Run and confirm failure.**

- [ ] **Step 3: Implement**
  - In `note.new`, set `last = run.state.last_folders[run.vault.path]`.
  - After `create_titled` succeeds, and only when `asked`, re-read the state with `runtime.read_state(run.env)`, set the entry, and `setup.save(run.env, state)`. Re-reading avoids overwriting changes made since load.
  - A save failure must not hide the created note. Open the note first, then save. If the save errors, let it raise; the note already exists.

- [ ] **Step 4: Run both suites, and confirm they pass.**

- [ ] **Step 5: Docs**
  - One line in the New Note docs: "remembers the last folder you picked, per vault; `rex do` and `folder=` don't change it".
  - A CHANGELOG bullet under Unreleased.

- [ ] **Step 6: Commit**: `git commit -m "New Note remembers the last folder"`
