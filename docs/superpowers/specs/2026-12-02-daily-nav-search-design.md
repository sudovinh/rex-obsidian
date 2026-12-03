# Previous/Next Daily Note and Search Notes

## Why

Obsidian's built-in daily navigation and full-text search are missing from Rex. They are
the first batch of built-in commands, chosen over porting custom QuickAdd macros so they
work for any vault.

## Goals

- Previous / Next Daily Note step to the nearest existing daily note.
- Search Notes finds notes containing some text and opens the pick.
- Both use each vault's own settings: daily folder and format, templates folder, Excluded
  files.

Non-goals: regex search, creating missing daily notes, weekly/monthly notes (later batch).
Anti-goal: anything that assumes a folder layout or date format.

## Design

**Previous / Next Daily Note** (`obsidian_daily_prev`, `obsidian_daily_next`):
- Start date: the daily note in the focused pane, known from its label. Otherwise today.
  `date=YYYY-MM-DD` sets it from `rex do`.
- Finding the start date: format each day from 10 years back to 1 year ahead with the
  vault's format and compare with the label. No date parsing, so any format works.
- Step: format each day before (after) the start, up to 10 years back (1 year ahead), and
  take the first existing note.
- Opens it in a new pane like other actions. Nothing found: "No earlier daily note" (or
  later). Nothing is created.
- Opens like Today, from the palette or `rex do`, and returns `{ path = rel }`.

**Pane labels:** every pane the plugin opens gets `<vault name>: <note path>` as its label
(`set_block_label`, max 128 chars, trimmed from the left). A failed label call only logs.

**Search Notes…** (`obsidian_search`):
- Asks for text (or `text=`). Literal, case-insensitive.
- Runs `find` with Find Note's prunes, `-exec grep -H -n -i -F -m 1 --null -- TEXT {} +`.
  grep exit 1 (no matches) is not an error.
- Pick list: note name, subtitle the first matching line (trimmed). Same item and byte
  caps as Find Note. Newest first.
- Headless: returns `{ path, line, text }` matches as data.

## Approaches

1. Pane labels plus formatted-date scan (chosen): works for any date format, no parser.
2. Parse moment formats back into dates: complex, fragile for odd formats.
3. Remember the last opened daily note in state: wrong when several panes are open.

Search: grep through the existing find listing (chosen) vs. reading every file in Lua
(slow, large vaults) vs. ripgrep (not installed everywhere).

## Left to the builder

Exact wording, module layout, how the label is trimmed.
