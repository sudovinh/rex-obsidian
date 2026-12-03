# Previous/Next Daily Note and Search Notes Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add Previous/Next Daily Note and Search Notes actions that work for any vault.

**Architecture:** `ui.open` labels each pane it opens with the note's vault path. A new `cmd/daily.lua` reads the focused pane's label, finds its date by formatting candidate days with the vault's format, then steps to the nearest existing daily note. A new `cmd/search.lua` runs `find … -exec grep` with Find Note's prunes and shows the matches in a pick list.

**Tech Stack:** Lua 5.1/LuaJIT, Rex plugin API, busted, luacheck, stylua.

**Spec:** `docs/superpowers/specs/2026-12-02-daily-nav-search-design.md`

## Global Constraints

- The search window is 10 years back (3650 days) and 1 year ahead (366 days) from the start date.
- No date parsing. Compare the label with `note.daily_path(run, t)` for candidate days.
- Labels are `<vault name>: <vault-relative path>`. Over 128 chars, keep the last 127 and prefix `…`. A failed `set_block_label` only logs `warn`.
- Messages: `No earlier daily note` / `No later daily note`. Nothing is created.
- Search is literal and case-insensitive (`grep -i -F`), one match per note (`-m 1`). It skips the same folders as Find Note (`findlist.prune_list`).
- Search caps: `find.MAX_ITEMS` items and 60 KB, like Find Note. Newest first.
- No `pcall`, `xpcall`, `io.popen`, `os.execute` or `rex.invoke` in `lua/`.
- Checks: `nix --extra-experimental-features 'nix-command flakes' shell nixpkgs#lua51Packages.busted nixpkgs#luajitPackages.luacheck nixpkgs#stylua -c sh -c 'make check && stylua --check .'`. Also run `busted` with `nixpkgs#findutils` added (GNU find).
- Commit messages are under 6 lines with no attribution. Docs are terse.

## Review Focus

1. A date format with folders (`YYYY/MM/YYYY-MM-DD`) steps across month and year folders. The test is in Task 2.
2. The focused pane is not a daily note (or has no label, or belongs to another vault's path): the start date is today. The test is in Task 2.
3. Search text with regex characters (`a.b`, `[x]`) or a leading `-` matches literally. The test is in Task 3.
4. A note path with spaces or a `:` is parsed correctly (hence `--null`). The test is in Task 3.
5. No matches: the user sees `No notes contain "<text>"`, not an error from grep's exit code. The test is in Task 3.

---

### Task 1: Label opened panes

**Files:**
- Modify: `lua/rex-obsidian/lib/ui.lua` (`M.open`), `spec/helper.lua` (allow `set_block_label = keys("session_id", "block_id", "label")`)
- Test: `spec/ui_spec.lua` (create if missing, otherwise add to the spec that covers `ui.open`)

**Interfaces:**
- Produces: `ui.label(rel) -> string`, which is the label text. `ui.open(run, rel, ctx)` sets it on the new block. `ui.open` now returns the block id.

- [ ] **Step 1: Failing tests**
  - `"labels the opened pane with the note path"`: after `ui.open(run, "Daily/2026-12-01.md")`, the fake recorded `set_block_label` with that block id and label `Daily/2026-12-01.md`.
  - `"trims long labels from the left"`: a 200-char rel gives a 128-char label that starts with `…` and ends with the rel's last 127 chars.
  - `"a failed label only logs"`: when `set_block_label` returns `nil, "boom"`, open still focuses the block and a `warn` is logged.
- [ ] **Step 2: Run and confirm they fail.**
- [ ] **Step 3: Implement.** Count chars with `utf8`-safe slicing on bytes. A byte cut is fine if it can't split a multibyte char: walk forward past continuation bytes (`0x80-0xBF`).
- [ ] **Step 4: Run both suites. All pass.**
- [ ] **Step 5: Commit** `Label opened panes with the note path`

### Task 2: Previous / Next Daily Note

**Files:**
- Modify: `lua/rex-obsidian/lib/cmd/note.lua` (`M.daily_path(run, t)`: `t` defaults to `run.now`)
- Create: `lua/rex-obsidian/lib/cmd/daily.lua`
- Modify: `lua/rex-obsidian/init.lua` (two builtins after `obsidian_today`), `docs/actions.md`, `CHANGELOG.md` Unreleased, `skills/rex-obsidian/SKILL.md` action list
- Test: `spec/cmd_daily_spec.lua`

**Interfaces:**
- Consumes: `ui.open` (Task 1), `note.daily_path(run, t)`, `dates.add_days`, `fs.exists`, `rex.session.describe_block({ block_id }).block.label`.
- Produces: `daily.step(opts, ctx, args, dir) -> { path = rel } | nil`, where `dir` is `-1` or `1`. Actions: `obsidian_daily_prev` ("Obsidian: Previous Daily Note"), `obsidian_daily_next` ("Obsidian: Next Daily Note"), args `{ date = "string?" }`.

- [ ] **Step 1: Failing tests** (fixed `run.now` via a stubbed `dates.now` returning 2026-12-02 noon)
  - `"steps back from today to the nearest note"`: notes for 11-28 and 11-30 exist. Prev opens `11-30` and returns `{ path = "<folder>/2026-11-30.md" }`.
  - `"steps from the focused daily note"`: the label is `<folder>/2026-11-30.md`. Prev opens 11-28. Next opens 12-01 (when it exists).
  - `"starts from today when the label isn't a daily note"`: labels `notes/x.md`, nil, and an empty `describe_block`.
  - `"date= sets the start"`: `date=2026-11-29`. Prev gives 11-28. A bad `date=2026-13-01` errors `Use date=YYYY-MM-DD`.
  - `"crosses folders in the format"`: format `YYYY/MM/YYYY-MM-DD`, notes `2025/12/2025-12-31.md` and `2026/01/2026-01-02.md`. Prev from 2026-01-02 gives 2025-12-31.
  - `"says when there is none"`: Prev errors `No earlier daily note`, Next errors `No later daily note`, and no file is created.
  - `"does not create today's note"`: running Prev leaves today's note absent.
- [ ] **Step 2: Run and confirm they fail.**
- [ ] **Step 3: Implement.**
  - Start date: `args.date` (match `^(%d%d%d%d)-(%d%d)-(%d%d)$`, then check it round-trips through `os.time`). Else the label of `ctx.block_id`: for `i` from -3650 to 366, if `note.daily_path(run, add_days(now, i)) == label`, that day. Else `run.now`.
  - Step: for `i` = 1..(3650 back or 366 ahead), take the first day whose path exists. Ahead means up to `now + 366`, not start + 366.
  - Open with `ui.open(run, rel, ctx)` and return `{ path = rel }`.
- [ ] **Step 4: Run both suites. All pass.**
- [ ] **Step 5: Docs.** One row each in `docs/actions.md`, a CHANGELOG bullet, and a SKILL.md line.
- [ ] **Step 6: Commit** `Previous and Next Daily Note`

### Task 3: Search Notes

**Files:**
- Modify: `lua/rex-obsidian/lib/findlist.lua` (`grep_argv`, `parse_grep`)
- Create: `lua/rex-obsidian/lib/cmd/search.lua`
- Modify: `lua/rex-obsidian/init.lua` (builtin after `obsidian_find`), `docs/actions.md`, `CHANGELOG.md`, `skills/rex-obsidian/SKILL.md`
- Test: `spec/findlist_spec.lua`, `spec/cmd_search_spec.lua`

**Interfaces:**
- Consumes: `findlist.prune_list`, `find.list_notes(run)` (for mtimes), `find.MAX_ITEMS`, `find.TIMEOUT`, `ui.open`.
- Produces:
  - `findlist.grep_argv(vault, prune, text) -> argv`: `find -H <vault> -mindepth 1 <prune group> -prune -o -name *.md -type f -exec grep -H -n -i -F -m 1 --null -e <text> {} +`.
  - `findlist.parse_grep(stdout, vault) -> { { rel, line, text } }`. Output lines are `path\0line:text`.
  - `search.run(opts, ctx, args) -> { matches = {...} } | nil`. The action is `obsidian_search` ("Obsidian: Search Notes…"), args `{ text = "string?" }`.

- [ ] **Step 1: Failing tests**
  - `findlist_spec`:
    - `"builds the grep argv"`: exact argv for `/v` with prune `{ "tpl" }` and text `-x`. It includes `-e`, `-x`.
    - `"parses null-separated grep output"`: `/v/a b.md\0` `3:has: colon` gives `{ rel = "a b.md", line = 3, text = "has: colon" }`. Lines that don't parse are skipped.
  - `cmd_search_spec` (real find and grep, host-OS fake):
    - `"lists matching notes with their first matching line"`: `a.md` has "Foo bar", `sub/b.md` has "x\nfoo", and `tpl/t.md` has "foo". Text `FOO` gives two items. Titles are `a` and `b`, subtitles are the trimmed lines, and the newest is first.
    - `"matches text literally"`: text `a.b` doesn't match `axb`. Text `[x]` matches `[x]`.
    - `"says when nothing matches"`: errors `No notes contain "zzz"`.
    - `"opens the pick"`: it opens the chosen note and labels it.
    - `"returns matches from rex do"`: origin `cli` with `text=foo` gives `{ matches = { { path, line, text }, … } }` without prompting. Without `text=`, it errors `Pass text=... to search from the command line.`
    - `"an empty search does nothing"`: input `""` returns nil without running find.
- [ ] **Step 2: Run and confirm they fail.**
- [ ] **Step 3: Implement.**
  - Treat any find exit as success, and parse stdout. Log stderr at `warn` when the exit isn't 0 or 1.
  - The pick title is `Obsidian: Search Notes`. The placeholder is `N notes contain "<text>"`. When trimmed, it reads `Showing X of N notes containing "<text>"`.
  - Cap the subtitle at 200 bytes, and reuse the byte budget approach in `findlist.items`.
- [ ] **Step 4: Run both suites. All pass.**
- [ ] **Step 5: Docs.** Rows in `docs/actions.md`, CHANGELOG, SKILL.md.
- [ ] **Step 6: Commit** `Search Notes`
