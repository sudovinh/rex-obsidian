# Development

Needs Lua 5.1, busted, luacheck, dkjson, and stylua.

```sh
make check   # luacheck, stylua --check, busted, install script tests
make fmt     # stylua
```

With Nix, `nix develop` gives you those tools and `nix flake check` runs the same checks
as CI.

`make test-install` runs `install.sh` and `uninstall.sh` against temp folders, cloning
from a local copy. It never reloads Rex or touches your config.

To try actions without reloading Rex, write a script that loads this checkout and run
one action from it:

```lua
-- try.lua
package.path = "/path/to/rex-obsidian/lua/?.lua;/path/to/rex-obsidian/lua/?/init.lua;" .. package.path
require("rex-obsidian").setup{ vaults = { { name = "test", path = "/path/to/a/copy" } } }
```

```sh
rex do ./try.lua --action obsidian_capture text=hello
```

Use a copy of a vault, not your real one.

The code lives in `lua/rex-obsidian/`, the layout Amber loads. The root `init.lua` only
adds `lua/` to `package.path` for plain clones.

To release, set `M.version` in `lua/rex-obsidian/init.lua`, rename `## Unreleased` in
`CHANGELOG.md` to `## X.Y.Z - <date>`, then push a `vX.Y.Z` tag. CI checks the two
match and publishes the release.
Also set `version` in `.claude-plugin/plugin.json`; Claude Code only offers the agent
skill update when that number changes.

Not yet checked in a running Rex: that the palette passes the pane it was opened from to
Save Pane Output.
