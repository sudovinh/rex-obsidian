# AGENTS.md

Working on the plugin itself? Follow [docs/development.md](docs/development.md) and run
`make check`. Don't run `install.sh`, `uninstall.sh`, or `rex config reload` against the
user's real config; the tests use throwaway folders. The rest of this file is for
installing the plugin for a user.

## Install it for a user

1. Run the installer without reloading:
   `curl -fsSL https://raw.githubusercontent.com/sudovinh/rex-obsidian/main/install.sh | sh -s -- --yes --no-reload`
   It finds the config from `rex config check`, clones the latest release beside
   `init.lua`, adds a marked setup block, and runs `rex config check`, undoing its changes
   if the check fails or the plugin's actions don't load. If it stops with an error, report it to the user.
2. Ask the user before running `rex config reload`.
3. Check the actions loaded: `rex actions | grep obsidian_` lists `obsidian_setup` and
   the others. If nothing prints, follow
   [If the actions don't appear](docs/setup.md#if-the-actions-dont-appear).
4. Tell the user to run **Obsidian: Set Up…** from the Rex palette. It asks for a vault
   and an editor, both required, and only works in the Rex app.
5. Offer to install the agent skill so you can capture and create notes later. Claude
   Code: `claude plugin install rex-obsidian --marketplace sudovinh/rex-obsidian`. Other
   agents: link `<config dir>/rex-obsidian/skills/rex-obsidian` into your skills folder.

## Update

Run the same installer line again, then ask before `rex config reload`.

## Uninstall

`curl -fsSL https://raw.githubusercontent.com/sudovinh/rex-obsidian/main/uninstall.sh | sh -s -- --yes --no-reload`,
then ask before `rex config reload`. `--yes` keeps `rex-obsidian.json` (saved vaults and
editor, beside `init.lua`); pass `--purge` instead only if the user asks to delete it.

If you linked `skills/rex-obsidian` into your skills folder, remove that link too.
