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
    if ok and type(layout) == "string" and layout_indices[layout] then
        return layout
    end

    return layouts[current]
end

local function cycle_layout(direction)
    direction = direction or 1
    if direction ~= 1 and direction ~= -1 then
        return false
    end

    local active_layout = read_current_layout()
    local active_index = layout_indices[active_layout] or current
    local next_index = ((active_index - 1 + direction) % #layouts) + 1
    local next_layout = layouts[next_index]

    local ok = pcall(hl.config, {
        general = {
            layout = next_layout,
        },
    })

    if not ok then
        return false
    end

    current = next_index
    return true, active_layout, next_layout
end

-- MainMod + V moves forward; MainMod + Shift + V moves backward.
-- Returns: success, previous_layout, next_layout.
change_layouts = function(direction)
    return cycle_layout(direction or 1)
end

-- Scrolling layout configuration.
hl.config({
    scrolling = {
        fullscreen_on_one_column = false,
        column_width = 0.98,
    },
})

-- Dwindle layout configuration.
hl.config({
    dwindle = {
        preserve_split = true,
    },
})

-- Master layout configuration.
hl.config({
    master = {
        new_status = "master",
    },
})

return {
    names = layouts,
    next = function()
        return cycle_layout(1)
    end,
    previous = function()
        return cycle_layout(-1)
    end,
}
