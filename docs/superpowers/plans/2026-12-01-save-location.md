# Choose Where to Save Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** New Note and Save Pane Output ask for a folder, and Capture and Capture Task ask for a note, each from a list of the open vault, with the current default first.

**Architecture:** A new `lib/location.lua` owns both questions (`folder`, `note`). The folder list comes from a `find -type d` built by `findlist` with the same prunes Find Note uses. The note list reuses Find Note's lister. Actions call `location` only when their place isn't pinned by a custom action.

**Tech Stack:** Lua 5.1/LuaJIT, Rex plugin API (`rex.ui.pick`, `rex.exec`), busted, luacheck, stylua.

**Spec:** `docs/superpowers/specs/2026-12-01-save-location-design.md`

## Global Constraints

- Nothing vault-specific: lists are read from the open vault each run; defaults come from its Obsidian settings or `setup{}`.
- The default is the first item, with `detail = "default"`; pressing Enter on it keeps today's behavior.
- Hidden from the folder list: dot folders, the templates folder, and Obsidian "Excluded files", via `findlist.prune_list(run.settings)`.
- The vault root is shown as `/`, with item id `/`, and returned as `""`.
- If the list would have only one item, the question is skipped and that item is used.
- Typed text that matches nothing is a new path. A leading `/` (other than `/` alone) or a path outside the vault is an error: `Type a path inside the vault, such as notes/ideas.` Nothing is written.
- `folder=` and `note=` skip the question. From `rex do` without them, the default is used with no error.
- A custom action's `new.folder` or `capture.target` pins the place, and that action never asks.
- `setup{ choose_location = false }` turns every question off. The default is `true`.
- The place is asked before the title or text.
- Caps match Find Note: `find.MAX_ITEMS` (2000) items and 60 KB.
- Run checks with `nix --extra-experimental-features 'nix-command flakes' shell nixpkgs#lua51Packages.busted nixpkgs#luajitPackages.luacheck nixpkgs#stylua -c make check` plus `stylua --check .`.
- Commit messages are under 6 lines and have no attribution lines. Docs are concise, with no ticket numbers.

## Review Focus

1. Folder names with spaces or glob characters (`[`, `*`) list correctly and are saved into. The test is in Task 1.
2. A default folder that doesn't exist yet (the Obsidian setting points at a missing folder) is still first, and saving creates it. The test is in Task 2.
3. A typed `../outside` or `/abs` is refused, and nothing is created. The test is in Task 1.
4. A folder listed in `app.json` `userIgnoreFilters` (`"Archive/"`) is hidden. The test is in Task 1.
5. Capture to the daily note when today's note can't be created (Templater or QuickAdd daily) still refuses before asking for text. The test is in Task 3.

---

### Task 1: Location module and folder listing

**Files:**
- Modify: `lua/rex-obsidian/lib/findlist.lua` (add the folder argv and parse)
- Modify: `lua/rex-obsidian/lib/cmd/find.lua` (make `list_notes` public)
- Modify: `lua/rex-obsidian/lib/config.lua` (add `choose_location`)
- Create: `lua/rex-obsidian/lib/location.lua`
- Test: `spec/location_spec.lua`, `spec/findlist_spec.lua`, `spec/config_spec.lua`

**Interfaces:**
- Produces:
  - `findlist.folders_argv(vault, prune) -> argv`: `find -H <vault> -mindepth 1 ( <same prune group> ) -prune -o -type d -print`.
  - `findlist.parse_folders(stdout, vault) -> { rel, ... }`: vault-relative and sorted.
  - `find.list_notes(run) -> entries`: today's local function, made public.
  - `location.folder(run, ctx, args, default) -> rel | nil`. `default` is a vault-relative folder (`""` is the root), and nil means cancelled.
  - `location.note(run, ctx, args, default) -> target | nil`. `default` is `"daily"` or a note path. The return value is `"daily"` or a vault-relative `.md` path.
  - `location.INSIDE = "Type a path inside the vault, such as notes/ideas."`
  - Config `choose_location`: boolean, default `true`.

- [ ] **Step 1: Write failing tests**
  - In `spec/findlist_spec.lua`, `folders_argv` contains `"-type", "d", "-print"` and the `-name .*` prune. `parse_folders("/v/b\n/v/a b\n", "/v")` equals `{ "a b", "b" }`.
  - In `spec/config_spec.lua`, `choose_location` defaults to `true`, and `"no"` is rejected with `must be a boolean`.
  - In `spec/location_spec.lua`, use `helper.fake_rex` on a tmpdir vault containing the folders `a`, `b [x]`, `.hidden`, `Templates` (the templates folder), and `Archive`, with `app.json` `userIgnoreFilters = { "Archive/" }`:
    - `"lists vault folders, default first"`: with default `"b [x]"`, the picked items' ids are `{ "b [x]", "/", "a" }`, item 1 has detail `"default"`, and no id is `.hidden`, `Templates`, or `Archive`.
    - `"returns the root as an empty string"`: answer `"/"` returns `""`.
    - `"skips the question when the vault has no folders"`: no picks are made, and the result is `""`.
    - `"uses folder= without asking"`: `args.folder = "a"` returns `"a"`.
    - `"uses the default from the command line"`: with `ctx` headless and no args, it returns the default and makes no picks.
    - `"uses the default when choose_location is false"`.
    - `"returns a typed new folder"`: `{ text = " new/sub/ " }` returns `"new/sub"`.
    - `"refuses paths outside the vault"`: `{ text = "../x" }` and `{ text = "/abs" }` raise `location.INSIDE`.
    - `"returns nil when cancelled"`.
    - For `note`, with notes `n1.md` (older) and `sub/n2.md` (newer):
      - The default `"daily"` gives a first item titled `Today's daily note` with id `daily`.
      - Then the notes come newest first.
      - Picking `daily` returns `"daily"`.
      - Typed `"ideas"` returns `"ideas.md"`.
      - Typed `"n1"` returns the existing `"n1.md"` (via `findlist.match`).
      - `note=` and headless follow the same rules as for folders.
      - A default note path is first with detail `default` and isn't listed twice.

- [ ] **Step 2: Run and confirm failure**: `busted spec/location_spec.lua spec/findlist_spec.lua spec/config_spec.lua` fails because `location` isn't defined.

- [ ] **Step 3: Implement**
  - The findlist functions are pure. `location` runs the argv with `fs.exec` and `find`'s timeout. It treats a non-zero exit the way Find Note does, as a logged warning.
  - It decides to skip when `args.<key>` is set, when `ui.headless(ctx)`, or when `run.opts.choose_location == false`, in that order.
  - It trims typed text and strips trailing `/`. `"/"` means root, any other leading `/` raises `INSIDE`, and a path that fails `paths.resolve` raises `INSIDE`.
  - Items use `icon = "folder"` or `"document"`. Pick titles are `"Obsidian: <action>: Folder"` and `"Obsidian: <action>: Note"`, passed in through `args._title` or an optional fifth parameter `title`; the implementer chooses which.

- [ ] **Step 4: Run and confirm pass**, then run the full check.

- [ ] **Step 5: Commit**: `git commit -m "Add location picker for folders and notes"`

### Task 2: New Note and Save Pane Output ask for a folder

**Files:**
- Modify: `lua/rex-obsidian/lib/cmd/note.lua` (`M.new`), `lua/rex-obsidian/lib/cmd/output.lua` (`M.run`), `lua/rex-obsidian/init.lua` (arg tables)
- Test: `spec/cmd_note_spec.lua`, `spec/cmd_output_spec.lua`, `spec/init_spec.lua`

**Interfaces:**
- Consumes: `location.folder(run, ctx, args, default)`.
- Produces: `NEW = { title = "string?", template = "string?", folder = "string?" }`. Save output's args are `{ title = "string?", folder = "string?" }`.

- [ ] **Step 1: Write failing tests**
  - `cmd_note_spec`:
    - `"asks for a folder before the title"`: the first prompt is the folder pick, and the note is created in the picked folder.
    - `"pinned folder never asks"`: with `spec = { folder = "Meetings" }`, there is no folder pick.
    - `"creates a missing default folder"`: the app's `newFileFolderPath = "Inbox"` doesn't exist and `folder=` isn't given. Headless with `title=x` creates `Inbox/x.md`.
  - `cmd_output_spec`:
    - `"asks for a folder, defaulting to save_output.folder"`: the default item is `save_output.folder`.
    - Without it, the default is the new-note folder.
    - `folder=` skips the question.
  - `init_spec`: `obsidian_new` and `obsidian_save_output` declare `folder`.

- [ ] **Step 2: Run and confirm failure.**

- [ ] **Step 3: Implement**
  - In `note.new`, when `spec.folder == nil`, call `location.folder(run, ctx, args, run.settings.new_file.folder)` before `ask_title`, then pass the result to `create_titled`. A nil result returns.
  - In `output.run`, do the same with default `run.opts.save_output.folder or run.settings.new_file.folder`, before `ask_title`.

- [ ] **Step 4: Run and confirm pass**, then run the full check.

- [ ] **Step 5: Commit**: `git commit -m "New Note and Save Pane Output ask for a folder"`

### Task 3: Capture and Capture Task ask for a note

**Files:**
- Modify: `lua/rex-obsidian/lib/cmd/capture.lua` (`M.run`), `lua/rex-obsidian/init.lua` (`TEXT` gets `note = "string?"`)
- Test: `spec/cmd_capture_spec.lua`, `spec/init_spec.lua`

**Interfaces:**
- Consumes: `location.note(run, ctx, args, default)`.

- [ ] **Step 1: Write failing tests**
  - `"asks for a note before the text"`: the first prompt is the note pick, and picking `daily` writes to today's note as before.
  - `"captures to a picked note"`: picking an existing note appends the entry there.
  - `"creates a typed new note"`: typed `ideas/new` creates `ideas/new.md` with only the entry.
  - `"pinned target never asks"`: with `spec = { target = "Log.md" }`, there is no note pick.
  - `"note= skips the question"` and `"rex do uses capture.target"`: headless with `text=` only writes to the default.
  - `"refuses an uncreatable daily note before asking for text"`: daily via `daily.quickadd`, the user picks `daily`, the existing refusal error is raised, and there is no text prompt.
  - Capture Task uses the same flow, with a `- [ ] ` entry.

- [ ] **Step 2: Run and confirm failure.**

- [ ] **Step 3: Implement**
  - In `capture.run`, when `spec` has no `target`, set `cfg.target = location.note(run, ctx, args, cfg.target)` (return on nil), then `check_target` as now.
  - For a non-daily target whose file is missing, `target_path` leaves creation to `write`. `fs.create` already makes parent folders.

- [ ] **Step 4: Run and confirm pass**, then run the full check.

- [ ] **Step 5: Commit**: `git commit -m "Capture asks which note to write to"`

### Task 4: Docs

**Files:**
- Modify: `docs/actions.md` (the `folder` and `note` args), `docs/configuration.md` (`choose_location`, plus a note on custom actions pinning), `README.md` only if it lists action arguments, `skills/rex-obsidian/SKILL.md` (`note=`/`folder=` for agents), `CHANGELOG.md` (`## Unreleased`)

- [ ] **Step 1:** Update each file in one or two lines per change, in the same terse style.
- [ ] **Step 2:** Run the full check.
- [ ] **Step 3: Commit**: `git commit -m "Docs: choose where to save"`
