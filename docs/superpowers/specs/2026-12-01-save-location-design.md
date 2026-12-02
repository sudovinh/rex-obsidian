# Choose where to save

## Why

Rex saves to one fixed place per action: New Note uses Obsidian's new-note location, Save
Pane Output uses `save_output.folder`, and Capture uses the daily note or
`capture.target`. Users want to pick the place from a list of their own vault's folders
or notes. Every vault is laid out differently, so nothing about one vault may be built
in.

## Goals

- New Note and Save Pane Output ask for a folder; Capture and Capture Task ask for a note.
- The current default is first and preselected, so Enter keeps today's behavior.
- The lists come from the open vault each run and follow its own Obsidian settings.

Non-goals: QuickAdd changes, new built-in commands (later work, which will reuse this).
Anti-goal: breaking `rex do` scripts or custom actions that already name a place.

## Design

- **Shared step** (`lib/location.lua`): `folder(run, ctx, args, default)` and
  `note(run, ctx, args, default)`. Every action calls these; none builds its own list.
- **Folder list:** every folder in the vault, by path, the default first and marked
  `default`. Hidden: dot folders, the templates folder, and Obsidian's "Excluded files"
  (the same prunes Find Note uses, via `findlist`). The vault root shows as `/` (vault
  root). No folders other than the root: skip the question.
- **Note list:** the default target first (`Today's daily note` when the target is
  `daily`, even before the note exists), then notes newest first, as Find Note lists them.
- **Typing:** filters the list. A typed path that doesn't exist creates it: a folder with
  `mkdir -p`; a note as an empty `.md` file before the entry is written. Paths stay
  inside the vault (no `..`; a leading `/` means the vault root); otherwise an error.
- **Order:** the place is asked before the text or title, so a refusal never loses
  typed text (as Capture does today).
- **Command line:** `folder=` and `note=` skip the question. From `rex do` without them,
  the default is used, as today.
- **Custom actions:** `new = { folder }` and `capture = { target }` set the place and
  skip the question.
- **Opt-out:** `setup{ choose_location = false }` keeps today's fixed places. Default on.
- **Large vaults:** the same caps as Find Note (2000 items, 60 KB); typing reaches the
  rest.

## Approaches

1. One shared step every action calls (chosen): one set of rules for defaults, hidden
   folders, new folders and `rex do`, and the later built-in commands get it for free.
2. Each action builds its own list: faster for one action, but behavior drifts across
   actions and vault layouts.

## Left to the builder

Exact wording, item icons, and how folder listing shares code with `findlist`.
Calls I made: the opt-out option, typed notes created empty, and the vault root as `/`.
