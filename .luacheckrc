std = "lua51"
max_line_length = 100
-- CI installs Lua and rocks inside the checkout.
exclude_files = { ".lua/**", ".luarocks/**", ".install/**" }

files["spec"] = { std = "+busted" }

-- Only these files may use the Rex runtime.
local runtime = { read_globals = { "rex" } }
files["lib/fs.lua"] = runtime
files["lib/ui.lua"] = runtime
files["lib/runtime.lua"] = runtime
files["lib/cmd"] = runtime
files["init.lua"] = runtime
