local paths = require("hypr_dots.paths")
local vars = require("hypr_dots.variables")

local function shell_quote(value)
    return "'" .. tostring(value):gsub("'", "'\\''") .. "'"
end

local function load_data_file(path)
    local chunk, load_error
    if _VERSION == "Lua 5.1" then
        chunk, load_error = loadfile(path)
        if chunk and type(setfenv) == "function" then
            setfenv(chunk, {})
        end
    else
        chunk, load_error = loadfile(path, "t", {})
    end

    if not chunk then
        error("Could not load theme " .. path .. ": " .. tostring(load_error))
    end

    local ok, result = pcall(chunk)
    if not ok then
        error("Theme failed while loading " .. path .. ": " .. tostring(result))
    end
    if type(result) ~= "table" then
        error("Theme must return a table: " .. path)
    end
    return result
end

local function discover_theme_files()
    local command = "find " .. shell_quote(paths.profiles)
        .. " -maxdepth 1 -type f -name '*.lua' -print 2>/dev/null"
    local pipe = io.popen(command, "r")
    if not pipe then
        error("Could not scan profiles directory")
    end

    local files = {}
    for path in pipe:lines() do
        files[#files + 1] = path
    end
    -- Some embedded Lua hosts (including compositor-owned runtimes) may reap
    -- the shell child themselves. In that case pclose can report ECHILD / 10
    -- even though the iterator reached EOF and all paths were read correctly.
    -- Do not abort module loading on that wait-status-only failure: the files
    -- are validated individually below, and an empty result is rejected later.
    local close_call_ok, close_ok, close_reason, close_code = pcall(pipe.close, pipe)
    local scan_succeeded = close_call_ok
        and (close_ok == true or close_ok == 0 or close_code == 0)
    local child_already_reaped = close_call_ok
        and tostring(close_reason):lower():find("no child process", 1, true) ~= nil
    if not scan_succeeded and not child_already_reaped then
        error("Could not finish scanning profiles directory ("
            .. tostring(close_reason) .. ": " .. tostring(close_code) .. ")")
    end
    table.sort(files)
    return files
end

local themes_by_id = {}
local ordered_themes = {}

for _, path in ipairs(discover_theme_files()) do
    local file_name = path:match("([^/]+)%.lua$")
    local id = file_name and string.lower(file_name) or nil
    if not id or not id:match("^[a-z0-9_%-]+$") then
        error("Theme filenames may contain only lowercase letters, numbers, _ and -: " .. path)
    end
    if id:match("^custom_%d+$") then
        error("Theme ID '" .. id .. "' is reserved for numbered custom snapshots")
    end
    if themes_by_id[id] then
        error("Duplicate theme id: " .. id)
    end

    local theme = load_data_file(path)
    if type(theme.name) ~= "string" or theme.name == "" then
        error("Theme " .. id .. " must define a non-empty name")
    end
    if type(theme.appearance) ~= "table" then
        error("Theme " .. id .. " must define an appearance table")
    end
    if type(theme.animation) ~= "table" then
        error("Theme " .. id .. " must define an animation table")
    end
    if theme.curves ~= nil and type(theme.curves) ~= "table" then
        error("Theme " .. id .. " curves must be a table")
    end

    theme.id = id
    local theme_order = tonumber(theme.order)
    if not theme_order or theme_order ~= theme_order
        or theme_order == math.huge or theme_order == -math.huge then
        theme_order = 1000
    end
    theme.order = theme_order
    theme.source = path
    themes_by_id[id] = theme
    ordered_themes[#ordered_themes + 1] = theme
end

-- Explicit order is user-configurable in variables.lua. Themes omitted from
-- that list are kept available and appended by their file-level `order`.
table.sort(ordered_themes, function(a, b)
    if a.order == b.order then
        return a.id < b.id
    end
    return a.order < b.order
end)

local discovered_by_id = themes_by_id
local explicitly_ordered = {}
local seen_configured_ids = {}
local ordered_discovered_ids = {}
local configured_order = vars.profile_order or {}
if type(configured_order) ~= "table" then
    error("variables.profile_order must be a table of profile IDs")
end
for index, id in ipairs(configured_order) do
    if type(id) ~= "string" or id == "" then
        error("variables.profile_order entry " .. tostring(index) .. " must be a non-empty string")
    end
    id = string.lower(id)
    if seen_configured_ids[id] then
        error("Duplicate profile ID in variables.profile_order: " .. id)
    end
    seen_configured_ids[id] = true

    local discovered = discovered_by_id[id]
    if discovered then
        explicitly_ordered[#explicitly_ordered + 1] = discovered
        ordered_discovered_ids[id] = true
    end
end
for _, theme in ipairs(ordered_themes) do
    if not ordered_discovered_ids[theme.id] then
        explicitly_ordered[#explicitly_ordered + 1] = theme
    end
end
ordered_themes = explicitly_ordered

if #ordered_themes == 0 then
    error("No valid theme files were found in " .. paths.profiles)
end

local M = {}

function M.get(name)
    if type(name) ~= "string" then return nil end
    return themes_by_id[string.lower(name)]
end

function M.names()
    local result = {}
    for index, theme in ipairs(ordered_themes) do
        result[index] = theme.id
    end
    return result
end

return M
