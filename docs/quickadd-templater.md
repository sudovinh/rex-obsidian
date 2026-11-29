# QuickAdd and Templater

QuickAdd choices run in Obsidian. Rex opens an `obsidian://quickadd` link, so Obsidian
must be installed on the machine running the Rex server and list the vault, and on Linux
`DISPLAY` or `WAYLAND_DISPLAY` must be set. Otherwise QuickAdd actions fail with
"QuickAdd needs Obsidian on this machine".

Rex shows the choice picker (Multi choices open a nested list) and asks for named values
such as `{{VALUE:project}}`, which it passes to QuickAdd as `value-project`. QuickAdd asks
for everything else in Obsidian, including unnamed `{{VALUE}}` and suggesters.

From the command line, pass values as `value_<name>=...`, quoting names with spaces:

```sh
rex do obsidian_quickadd choice="Capture Task" value_project=Rex 'value_due date=Friday'
```

Names containing a comma can't be filled from Rex. To pass values like `1.10` exactly,
see [From the command line](actions.md#from-the-command-line).

Templater code (`<% ... %>`) is never written into a note. A template that contains it
creates the note empty and shows a message. When Capture creates today's note this way,
it still writes the entry and only logs the message. To use a Templater template, make a
QuickAdd choice for it and add a `quickadd`
[custom action](configuration.md#custom-actions). For daily notes made by
Templater or QuickAdd, set `daily.quickadd` to the choice name, plus `daily.folder` and
`daily.format` so capture can find the note. Capture refuses to create that note itself;
run Today first.
