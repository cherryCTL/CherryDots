local M = {}

-- Register every shortcut through one checked boundary. Hyprland may return
-- false without throwing when a binding is rejected; do not silently ship a
-- partially registered key map.
function M.register(chord, action, options)
    if type(chord) ~= "string" or chord == "" then
        error("A non-empty keybind chord is required", 2)
    end
    if action == nil then
        error("Keybind action for " .. chord .. " is missing", 2)
    end

    local ok, result = pcall(hl.bind, chord, action, options)
    if not ok then
        error("Could not register keybind " .. chord .. ": " .. tostring(result), 2)
    end
    if result == false then
        error("Hyprland rejected keybind " .. chord, 2)
    end
    return result
end

-- One source of truth for directional aliases across the Hyprland config.
-- Arrow keys and their Vim-style equivalents always represent the same action.
local DIRECTIONAL_PAIRS = {
    LEFT = "H",
    RIGHT = "L",
    UP = "K",
    DOWN = "J",
    H = "LEFT",
    L = "RIGHT",
    K = "UP",
    J = "DOWN",
}

function M.equivalents(key, directional)
    local original = tostring(key)
    if directional == false then
        return { original }
    end

    local normalized = original:upper()
    local alias = DIRECTIONAL_PAIRS[normalized]
    if not alias then
        return { original }
    end

    -- Keep all directional keysyms canonical. This prevents lower/upper-case
    -- Arrow/HJKL declarations from becoming subtly different bindings.
    return { normalized, alias }
end

local function modifier_prefix(modifiers)
    if type(modifiers) == "string" then
        return modifiers:gsub("^%s+", ""):gsub("%s+$", "")
    end

    if type(modifiers) == "table" then
        return table.concat(modifiers, " + ")
    end

    return ""
end

-- Bind one directional action to both key styles. Pass { directional = false }
-- for literal H/J/K/L shortcuts that are not intended as navigation aliases.
function M.bind(modifiers, key, action, options)
    options = options or {}
    local prefix = modifier_prefix(modifiers)
    local bound = {}

    for _, equivalent in ipairs(M.equivalents(key, options.directional)) do
        local chord = prefix ~= "" and (prefix .. " + " .. equivalent) or equivalent
        M.register(chord, action, options.bind_options)
        bound[#bound + 1] = chord
    end

    return bound
end

return M
