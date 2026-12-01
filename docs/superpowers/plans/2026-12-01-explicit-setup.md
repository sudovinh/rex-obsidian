# Explicit Set Up Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** No action runs until the vault and editor are explicitly confirmed; Set Up shows what the editor really resolves to and warns about GUI editors.

**Architecture:** A new `lib/editor.lua` owns the editor: the `$EDITOR` marker, GUI detection, resolving the login shell's `$VISUAL`/`$EDITOR`, and the editor question. Set Up and Set Editor both use it. `runtime.load` reports a missing editor like a missing vault, and `runtime.ensure` routes that to Set Up or Set Editor.

**Tech Stack:** Lua 5.1 on the Rex Lua API; busted, luacheck, stylua.

**Spec:** `docs/superpowers/specs/2026-12-01-explicit-setup-design.md`

## Global Constraints

- Run checks with the nix toolchain (no Lua on this Mac):
  `nix --extra-experimental-features 'nix-command flakes' shell nixpkgs#lua51Packages.busted nixpkgs#lua51Packages.luacheck nixpkgs#lua51Packages.dkjson nixpkgs#stylua --command make check`
  Below, `CHECK` means this command; `TEST <file>` means the same with `--command busted <file>`.
- The marker is the one-word list `{ "$EDITOR" }`; the state file format is unchanged.
- The shell lookup prints `@@REXED@@` before the value, because rc files print noise.
- Prompts never run from `rex do` (`ui.headless(ctx)`); those paths raise instead.
- Lib code never uses `io.popen`; use `fs.exec`.
- Commit messages under 6 lines, no attribution lines.

## Review Focus

- Shell lookup hangs or prints junk (flox, direnv banners): must time out (5s) and show `now: unknown`, never block Set Up. Test in Task 1.
- `EDITOR` unset everywhere: lookup returns `vi`, shown as `now: vi`. Test in Task 1.
- Typing an empty command in "Type a command…": asks again, doesn't save `{}`. Test in Task 2.
- An existing state file with vaults but no editor (the reported machine): the next in-app action opens Set Up; `rex do` fails with the Set Up message. Test in Task 4.
- `setup{ vaults }` with no editor: only the editor question, never "Vaults are set in init.lua". Test in Task 4.

---

### Task 1: Editor basics and opening a note with the marker

**Files:**
- Create: `lua/rex-obsidian/lib/editor.lua`
- Modify: `lua/rex-obsidian/lib/ui.lua` (`editor_options`)
- Modify: `spec/helper.lua` (`fake_rex` gains `shell_editor`)
- Test: `spec/editor_spec.lua` (new), `spec/runtime_spec.lua` (`ui.open`)

**Interfaces:**
- Produces, in `lib/editor.lua`:
  - `M.ENV = "$EDITOR"`
  - `M.is_env(argv) -> boolean`: true for `{ "$EDITOR" }` only.
  - `M.is_gui(argv) -> boolean`: basename of `argv[1]` in `code, cursor, subl, zed, mate, mvim, open, bbedit`, or any later arg equal to `--wait` or `-w`.
  - `M.resolve(env) -> string|nil`: runs `fs.exec({ shell, "-lic", 'printf "\\n@@REXED@@%s\\n" "${VISUAL:-${EDITOR:-vi}}"' }, 5)`, `shell = env.SHELL` if set else `/bin/sh`; returns the trimmed text after the last `@@REXED@@`, or nil on failure, timeout, or no marker.
  - `M.describe(argv, resolved) -> string`: `"$EDITOR (" .. (resolved or "unknown") .. ")"` for the marker, else words joined by spaces.
- Produces, in `spec/helper.lua`: `fake_rex{ shell_editor = "x" | false }`. For argv with `argv[2] == "-lic"`: a string answers `"noise\n@@REXED@@" .. x .. "\n"`, `false` answers a failed result (`code = 1`). Default `"vi"`. Tests must never run the real login shell.

- [ ] **Step 1: Write failing tests** in `spec/editor_spec.lua`:
  - `is_env`: true for `{ "$EDITOR" }`; false for `{ "$EDITOR", "x" }`, `{ "vim" }`, `nil`.
  - `is_gui`: true for `{ "code", "--wait" }`, `{ "/usr/local/bin/subl" }`, `{ "nvim", "-w" }`; false for `{ "nvim" }`, `{ "vim", "-p" }`.
  - `resolve`: with `shell_editor = "code --wait"` returns `"code --wait"` and the exec argv starts `{ "/bin/zsh", "-lic" }` when `env.SHELL = "/bin/zsh"`. With `shell_editor = false` returns nil. With no `SHELL` it uses `/bin/sh`.
  - `describe`: `({ "$EDITOR" }, "code --wait")` → `"$EDITOR (code --wait)"`; `({ "$EDITOR" }, nil)` → `"$EDITOR (unknown)"`; `({ "nvim", "-p" })` → `"nvim -p"`.
  - In `spec/runtime_spec.lua` `ui.open`: add `"uses the shell fallback for the $EDITOR marker"`. `run_with({ editor = { "$EDITOR" } })` gives the same options as the default-editor test (`sh -c` command, `interactive = true`).
- [ ] **Step 2: Run** `TEST spec/editor_spec.lua spec/runtime_spec.lua`. Expect failures: module not found, and the marker passed as a command.
- [ ] **Step 3: Implement** `lib/editor.lua`, the helper option, and in `ui.editor_options` take the direct-command branch only when `editor and not editor_lib.is_env(editor)`.
- [ ] **Step 4: Run** `CHECK`. Expect all passing.
- [ ] **Step 5: Commit** `Add editor helpers and the $EDITOR marker`.

### Task 2: The editor question, used by Set Editor

**Files:**
- Modify: `lua/rex-obsidian/lib/editor.lua` (add `ask`)
- Modify: `lua/rex-obsidian/lib/cmd/editor.lua`
- Modify: `lua/rex-obsidian/lib/cmd/setup.lua` (delete `ask_editor`; keep `split`)
- Test: `spec/editor_spec.lua`, `spec/cmd_editor_spec.lua`

**Interfaces:**
- Consumes: Task 1's `ENV`, `is_gui`, `resolve`; `setup.split(command) -> argv`.
- Produces: `editor.ask(env, saved, title) -> argv|nil, resolved`. `saved` is a list or nil; `title` defaults to `"Obsidian: Set Up: Editor"`. Returns nil if cancelled. `resolved` is `resolve(env)`, called once per `ask`.

Flow (exact copy):
1. `ui.pick{ title, items = { { id = "env", title = "Use $EDITOR", detail = "now: " .. (resolved or "unknown") }, { id = "type", title = "Type a command…" } } }`
2. `"type"`: `ui.input{ title, placeholder = "Such as nvim", value = <saved joined, unless saved is the marker or nil; else resolved> }`. If it splits to `{}`, go back to 1.
3. If `is_gui(argv)`, or the choice is `"env"` and `resolved` splits to a GUI argv: `ui.pick{ title = "Opens outside Rex", items = { { id = "use", title = "Use it anyway", subtitle = "Notes open in another app; the pane waits until you close the file." }, { id = "back", title = "Pick another editor" } } }`. `"back"` goes to 1.
4. Return `argv` (`{ ENV }` for `"env"`), `resolved`.

- [ ] **Step 1: Write failing tests** in `spec/editor_spec.lua` (`describe("editor.ask")`), using `helper.fake_rex{ answers = ..., shell_editor = ... }`:
  - `"saves the marker for Use $EDITOR"`: answers `{ "env" }`, `shell_editor = "nvim"` → `{ "$EDITOR" }`; `prompts[1].items[1].detail == "now: nvim"`.
  - `"shows unknown when the shell lookup fails"`: `shell_editor = false` → detail `"now: unknown"`.
  - `"typed command starts with the saved one"`: saved `{ "hx" }`, answers `{ "type", "nvim -p" }` → `{ "nvim", "-p" }`; `prompts[2].value == "hx"`.
  - `"typed command starts with the resolved one when the marker is saved"`: saved `{ "$EDITOR" }`, `shell_editor = "vim"` → `prompts[2].value == "vim"`.
  - `"asks again after an empty command"`: answers `{ "type", "  ", "type", "vim" }` → `{ "vim" }`.
  - `"confirms a GUI editor"`: answers `{ "type", "code --wait", "use" }` → `{ "code", "--wait" }`; `prompts[3].title == "Opens outside Rex"`.
  - `"confirms when $EDITOR is a GUI editor"`: `shell_editor = "code --wait"`, answers `{ "env", "use" }` → `{ "$EDITOR" }`.
  - `"goes back from the GUI warning"`: answers `{ "type", "code -w", "back", "type", "vim" }` → `{ "vim" }`.
  - `"returns nil when cancelled at any step"`: cancel at the pick, the input, and the warning → nil each time.
- [ ] **Step 2: Update `spec/cmd_editor_spec.lua`** to the new flow:
  - Prompt answers become `{ "type", "<cmd>" }`. The title check stays `"Obsidian: Set Editor"`.
  - Replace `"clears the saved editor when the answer is empty"` and `"starts empty with no saved editor..."` with `"saves the marker"` (answers `{ "env" }` → state editor `{ "$EDITOR" }`).
  - CLI: `editor = ""` now raises `"Set Editor needs a command; editor=$EDITOR uses your shell's."`; `editor = "$EDITOR"` saves the marker.
- [ ] **Step 3: Run** `TEST spec/editor_spec.lua spec/cmd_editor_spec.lua`. Expect failures.
- [ ] **Step 4: Implement** `editor.ask`. In `cmd/editor.lua`, call `editor_lib.ask(sys.env, state.editor, "Obsidian: Set Editor")`, reject an empty CLI value with the message above, and always save `state.editor = argv`. In `setup.run`, call `editor_lib.ask(sys.env, state.editor)` for now (Task 3 finishes Set Up).
- [ ] **Step 5: Update `spec/cmd_setup_spec.lua` answer lists.** Every editor answer `"nvim"` becomes `"type", "nvim"`. Prompt indices after the editor shift by +1 (daily pick is `prompts[4]`, summary `prompts[5]` when no daily step). Delete the two "starts the editor empty..." / "leaves the editor empty..." tests. `"fills in the saved editor"` now checks `prompts[3].value == "code -w"`. Do the same for answer lists in `init_spec` and `runtime_spec` that drive Set Up.
- [ ] **Step 6: Run** `CHECK`. Expect all passing.
- [ ] **Step 7: Commit** `Ask for the editor with a pick and warn on GUI editors`.

### Task 3: Set Up confirms the vault and shows the editor

**Files:**
- Modify: `lua/rex-obsidian/lib/cmd/setup.lua` (`ask_vault`, `confirm`, `run`)
- Test: `spec/cmd_setup_spec.lua`

**Interfaces:**
- Consumes: `editor.ask` → `argv, resolved`; `editor.describe(argv, resolved)`.

- [ ] **Step 1: Write failing tests:**
  - `"asks before using a folder without .obsidian"`: answers `{ dir, "use", "type", "nvim", "defaults", "save" }` → saved. `prompts[2].title == "Obsidian: Set Up: Not an Obsidian vault"` with items `use` ("Use it anyway", subtitle the path) and `back` ("Pick another folder"). No `warn` log. Replaces `"warns when the folder has no .obsidian"`.
  - `"picks another folder after going back"`: answers `{ dir, "back", vault, "type", "nvim", "save" }` → `~/vault` saved.
  - `"shows the editor in the summary"`: answers `{ FIXTURE, "env", "defaults", "save" }` with `shell_editor = "vim"` → the summary has an item `id = "editor"`, `title = "Editor"`, `icon = "document"`, `detail = "$EDITOR (vim)"`, second after Save. State editor is `{ "$EDITOR" }`.
- [ ] **Step 2: Run** `TEST spec/cmd_setup_spec.lua`. Expect the new tests failing.
- [ ] **Step 3: Implement.** `ask_vault` loops: on a folder without `.obsidian`, show the pick above; `back` re-asks, nil cancels. `confirm(path, s, choice_count, editor_detail)` inserts the Editor row. `run` saves `state.editor = argv` (never nil now).
- [ ] **Step 4: Run** `CHECK`. Expect all passing.
- [ ] **Step 5: Commit** `Set Up confirms non-vault folders and shows the editor`.

### Task 4: Actions require a confirmed editor

**Files:**
- Modify: `lua/rex-obsidian/lib/runtime.lua` (`load`, `ensure`)
- Test: `spec/runtime_spec.lua`, `spec/cmd_setup_spec.lua` (`runtime.ensure with onboarding`), `spec/init_spec.lua`, and the cmd specs listed in Step 1

**Interfaces:**
- Produces: `runtime.NO_EDITOR = "no editor configured"`. `load` returns it after the vault checks pass when `eff.editor` is nil.

`ensure` on `NO_VAULT` or `NO_EDITOR`:
- Headless: `NO_VAULT` keeps `"No vault is configured. Run Obsidian: Set Up."`. `NO_EDITOR` raises `"No editor is set. Run Obsidian: Set Up."`, or `"No editor is set. Run Obsidian: Set Editor."` when `opts.vaults` is set.
- In app: with `opts.vaults` set, call `require("rex-obsidian.lib.cmd.editor").run(opts, ctx, {})`; otherwise `setup.run(opts, ctx, sys)`. A nil return means cancelled, so return nil. Then `load` again.

- [ ] **Step 1: Fix fixtures.** Specs that build `opts` with `vaults` but no `editor` (`cmd_capture`, `cmd_find`, `cmd_note`, `cmd_output`, `cmd_quickadd`, `init_spec`) get `editor = { "vi" }`. Saved state fixtures used by actions get `editor = { "vi" }`. 
- [ ] **Step 2: Write failing tests:**
  - `runtime.load` `"reports no editor when vaults are saved without one"` → `nil, runtime.NO_EDITOR`.
  - `runtime.ensure` `"runs Set Up when the saved file has no editor"`: state has a vault, no editor; answers `{ vault, "type", "nvim", "save" }` → run with `eff.editor == { "nvim" }`.
  - `"asks only for the editor when vaults come from init.lua"`: `opts{ vaults = ... }`, answers `{ "type", "nvim" }` → run loads; `prompts[1].title == "Obsidian: Set Editor"`.
  - `"fails from the command line without an editor"`: both messages above, `origin = "cli"`, no prompts.
  - `"returns nil when the editor question is cancelled"`.
- [ ] **Step 3: Run** `TEST spec/runtime_spec.lua spec/cmd_setup_spec.lua`. Expect failures.
- [ ] **Step 4: Implement** `NO_EDITOR` and the `ensure` routing.
- [ ] **Step 5: Run** `CHECK`. Expect everything passing.
- [ ] **Step 6: Commit** `Require a confirmed editor before actions run`.

### Task 5: Docs and changelog

**Files:**
- Modify: `docs/setup.md` (Set Up steps 1-2, the "not set up" rule, Set Editor line), `docs/configuration.md` (`editor` default line), `docs/actions.md` (Set Editor row: no clearing; `editor=$EDITOR`), `README.md` (First run line), `skills/rex-obsidian/SKILL.md` (the new `No editor is set...` messages), `CHANGELOG.md` (new `## Unreleased` section).

- [ ] **Step 1: Update the docs.** Keep the existing terse style. Say: an editor is required; "Use $EDITOR" follows your shell's value each time a note opens; GUI editors open notes outside Rex and the pane waits; folders without `.obsidian` ask first.
- [ ] **Step 2: Changelog** under `## Unreleased`: Set Up and actions require a confirmed editor (existing installs without one get Set Up once); the editor question shows what `$EDITOR` resolves to and warns about GUI editors; non-vault folders ask before use; the summary shows the editor; Set Editor no longer clears.
- [ ] **Step 3: Run** `CHECK`. Expect passing.
- [ ] **Step 4: Commit** `Docs: explicit Set Up and editor`.

### Task 6: Try it in Rex

- [ ] **Step 1:** Back up `~/.config/rex/rex-obsidian.json` to the scratchpad. Remove its `editor` key, then run `rex config reload`.
- [ ] **Step 2:** Run `rex do obsidian_today` and expect `No editor is set. Run Obsidian: Set Up.`
- [ ] **Step 3:** Ask the user to run **Obsidian: Today** from the palette. Check that Set Up shows `Use $EDITOR` with `now: code --wait`, then the GUI warning, then the summary with the Editor row.
- [ ] **Step 4:** Restore the backed-up state file and reload.
