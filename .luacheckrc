std = "lua51"
max_line_length = 100
-- CI installs Lua and rocks inside the checkout.
exclude_files = { ".lua/**", ".luarocks/**", ".install/**" }

files["spec"] = { std = "+busted" }

-- Only these files may use the Rex runtime.
local runtime = { read_globals = { "rex" } }
files["lua/rex-obsidian/lib/fs.lua"] = runtime
files["lua/rex-obsidian/lib/ui.lua"] = runtime
files["lua/rex-obsidian/lib/location.lua"] = runtime
files["lua/rex-obsidian/lib/runtime.lua"] = runtime
files["lua/rex-obsidian/lib/cmd"] = runtime
files["lua/rex-obsidian/init.lua"] = runtime
