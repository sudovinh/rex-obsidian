# AGENTS.md

Working on the plugin itself? See [docs/development.md](docs/development.md). The rest
of this file is for installing it for a user.

## Install it for a user

1. Find the Rex config directory: run `rex config check` and take the folder of the
   `init.lua` path it prints after `path:`. Don't assume `~/.config/rex`.
2. Clone into it:
   `git clone https://github.com/sudovinh/rex-obsidian <config dir>/rex-obsidian`
3. If `init.lua` doesn't already require `rex-obsidian`, append:

   ```lua
   local ok, obsidian = pcall(require, "rex-obsidian")
   if ok then
     obsidian.setup({})
   else
     rex.log("error", "rex-obsidian: " .. tostring(obsidian))
   end
   ```

4. Run `rex config check` and fix any errors.
5. Ask the user before running `rex config reload`.
6. Check the actions loaded: `rex actions | grep obsidian_` lists `obsidian_setup` and
   the others. If nothing prints, follow
   [If the actions don't appear](docs/setup.md#if-the-actions-dont-appear).
7. Tell the user to run **Obsidian: Set Up…** from the Rex palette. It asks for a vault
   and an editor, both required, and only works in the Rex app.
8. Offer to link `skills/rex-obsidian` into your skills folder so you can capture and
   create notes later.

## Update

`git -C <config dir>/rex-obsidian pull`, then ask before `rex config reload`.

## Uninstall

1. Remove the `rex-obsidian` block from `init.lua`.
2. Delete `<config dir>/rex-obsidian`.
3. Ask before `rex config reload`.

`rex-obsidian.json` beside `init.lua` holds the saved vaults and editor. Mention it; don't
delete it unless the user says so.
