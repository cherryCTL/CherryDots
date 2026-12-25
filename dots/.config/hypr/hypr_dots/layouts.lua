-- Built-in Hyprland layouts available in 0.57.x.
-- Keep this list as the single source of truth for the layout switcher.
local layouts = {
    "dwindle",
    "scrolling",
    "master",
    "monocle",
}

local layout_indices = {}
for index, name in ipairs(layouts) do
    layout_indices[name] = index
end

local current = 1

local function read_current_layout()
    local ok, layout = pcall(hl.get_config, "general.layout")
    if not ok then
        return nil, "Could not read the active layout: " .. tostring(layout)
    end
    if layout == nil then
        return layouts[current]
    end
    if type(layout) == "string" and layout_indices[layout] then
        return layout
    end
    return nil, "Hyprland returned an unsupported active layout: " .. tostring(layout)
end

local function cycle_layout(direction)
    direction = direction or 1
    if direction ~= 1 and direction ~= -1 then
        return false
    end

    local active_layout, read_error = read_current_layout()
    if not active_layout then
        return false, nil, nil, read_error
    end
    local active_index = layout_indices[active_layout]
    local next_index = ((active_index - 1 + direction) % #layouts) + 1
    local next_layout = layouts[next_index]

    local ok, result = pcall(hl.config, {
        general = {
            layout = next_layout,
        },
    })

    if not ok or result == false then
        local detail = ok and "Hyprland rejected the layout change" or tostring(result)
        return false, active_layout, nil, detail
    end

    current = next_index
    return true, active_layout, next_layout
end

-- Layout changes are exposed through this module instead of a global.
-- Returns: success, previous_layout, next_layout.

-- Scrolling layout configuration.
-- Apply the layout defaults in one compositor call. This reduces startup
-- config dispatches and avoids leaving only a subset configured if a call
-- fails partway through.
local config_ok, config_result = pcall(hl.config, {
    scrolling = {
        fullscreen_on_one_column = false,
        -- Two side-by-side columns use about 90% of the monitor width.
        column_width = 0.45,
    },
    dwindle = {
        preserve_split = true,
    },
    master = {
        -- Keep the master pane at 70% and the slave area at 30%.
        mfact = 0.70,
        new_status = "master",
    },
})

if not config_ok then
    error("Could not apply tiling layout settings: " .. tostring(config_result))
end
if config_result == false then
    error("Hyprland rejected tiling layout settings")
end

return {
    names = layouts,
    next = function()
        return cycle_layout(1)
    end,
    previous = function()
        return cycle_layout(-1)
    end,
    change = cycle_layout,
}
