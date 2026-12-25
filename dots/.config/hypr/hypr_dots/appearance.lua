-- ============================================================
-- APPEARANCE MODULE API
-- The switcher and keybinds live in shortcuts_system.lua.
-- ============================================================

-- Every profile receives a complete baseline before its own values are
-- applied. This prevents settings changed at runtime (for example blur
-- size/passes, wobble, glow, motion blur, or omitted blur fields) from
-- leaking into the next appearance profile.
local appearance_defaults = {
    general = {
        border_size = 1,
        gaps_in = 0,
        gaps_out = 0,
        gaps_workspaces = 0,
        -- Border theme colors are owned exclusively by noctalia.lua.
        -- Do not define active/inactive or group border colors in profiles.
    },
    render = {
        use_shader_blur_blend = false,
    },
    group = {
        groupbar = {
            enabled = true,
            blur = false,
            disable_when_only = false,
            font_size = 8,
            font_weight_active = "normal",
            font_weight_inactive = "normal",
            gaps_in = 2,
            gaps_out = 2,
            gradients = false,
            gradient_round_only_edges = true,
            gradient_rounding = 2,
            gradient_rounding_power = 2.0,
            height = 14,
            indicator_gap = 0,
            indicator_height = 3,
            keep_upper_gap = true,
            middle_click_close = true,
            priority = 3,
            render_titles = true,
            round_only_edges = true,
            rounding = 1,
            rounding_power = 2.0,
            scrolling = true,
            stacked = false,
            -- Noctalia owns all groupbar title/background colors.
            -- Keep profile definitions limited to geometry and behavior.
            text_offset = 0,
            text_padding = 0,
        },
    },
    decoration = {
        active_opacity = 1.0,
        inactive_opacity = 1.0,
        fullscreen_opacity = 1.0,
        border_part_of_window = true,
        dim_inactive = false,
        dim_modal = true,
        dim_strength = 0.5,
        dim_special = 0.2,
        dim_around = 0.4,
        rounding = 0,
        rounding_power = 2.0,
        shadow = {
            enabled = false,
            range = 0,
            render_power = 1,
        },
        glow = {
            enabled = false,
            range = 10,
            render_power = 3,
        },
        motion_blur = {
            enabled = false,
            samples = 7,
        },
        wobble = {
            enabled = false,
            mesh = 14,
            stiffness = 160.0,
            damping = 7.2,
            mass = 1.2,
            intensity = 0.40,
            value_epsilon = 0.20,
            velocity_epsilon = 1.6,
        },
        blur = {
            enabled = false,
            variant = "kawase",
            size = 1,
            passes = 1,
            noise = 0.0,
            contrast = 1.0,
            brightness = 1.0,
            vibrancy = 0.0,
            vibrancy_darkness = 0.0,
            ignore_opacity = false,
            input_methods = false,
            input_methods_ignorealpha = 0.2,
            new_optimizations = true,
            popups = false,
            popups_ignorealpha = 0.2,
            proportional = false,
            special = false,
            xray = false,

            -- Keep the settings for every variant in the live profile tree.
            -- Switching variants therefore does not discard their tuning.
            acrylic = {
                aberration = 0.025,
                bulb = 48.0,
                clarity = 0.82,
                refraction = 24.0,
            },
            aurora = {
                intensity = 0.35,
                speed = 1.0,
            },
            drops = {
                speed = 3.0,
            },
            fluid_jar = {
                distortion = 8.0,
                fill_amount = 0.5,
                mass = 1.4,
                precision = 2.0,
                speed = 3.7,
                turbulence = 1.2,
            },
            glass = {
                refraction = 20.0,
                roughness = 1.0,
                size = 40.0,
            },
            haze = {
                intensity = 0.35,
                iridescence = 0.7,
            },
            heat_shimmer = {
                speed = 1.0,
            },
            ripple = {
                duration = 0.45,
                radius = 400.0,
                strength = 30.0,
                width = 32.0,
            },
            water = {
                damping = 0.95,
                duration = 12.0,
                radius = 20.0,
                speed = 0.76,
                strength = 32.0,
            },
        },
    },
}

local function deep_copy(value)
    if type(value) ~= "table" then
        return value
    end

    local copy = {}
    for key, nested_value in pairs(value) do
        copy[key] = deep_copy(nested_value)
    end
    return copy
end

local function deep_merge(destination, source)
    for key, value in pairs(source) do
        if type(value) == "table" and type(destination[key]) == "table" then
            deep_merge(destination[key], value)
        else
            destination[key] = deep_copy(value)
        end
    end
    return destination
end

local theme_registry = require("hypr_dots.theme_registry")
local M = {}
local profiles_by_name = {}

local FONT_WEIGHT_PATHS = {
    ["group.groupbar.font_weight_active"] = true,
    ["group.groupbar.font_weight_inactive"] = true,
}

local FONT_WEIGHT_PRESETS = {
    thin = true,
    ultralight = true,
    light = true,
    semilight = true,
    book = true,
    normal = true,
    medium = true,
    semibold = true,
    bold = true,
    ultrabold = true,
    heavy = true,
    ultraheavy = true,
}

-- Color values are a special Hyprland config type: depending on the option
-- and the Lua API representation, a value may be a legacy ARGB integer or a
-- string such as rgba(...), rgb(...), or #RRGGBB[AA]. Treating these as a
-- plain Lua number/string type caused valid live values to be rejected by
-- full appearance snapshots (Power Saver and Custom Profiles).
local COLOR_PATHS = {
    ["decoration.shadow.color"] = true,
    ["decoration.shadow.color_inactive"] = true,
    ["decoration.glow.color"] = true,
    ["decoration.glow.color_inactive"] = true,
    ["decoration.blur.acrylic.tint"] = true,
    ["decoration.blur.aurora.color1"] = true,
    ["decoration.blur.aurora.color2"] = true,
    ["decoration.blur.fluid_jar.color"] = true,
}

function M.is_color_path(path)
    if type(path) ~= "string" then return false end
    local normalized = path:gsub("^appearance%.", "")
    return COLOR_PATHS[normalized] == true
end

function M.is_valid_color_value(value)
    if type(value) == "string" then
        return value:match("%S") ~= nil
    end
    if type(value) ~= "number" or value ~= value
        or value == math.huge or value == -math.huge then
        return false
    end
    return value % 1 == 0 and value >= 0 and value <= 0xFFFFFFFF
end

function M.normalize_color_value(value)
    if not M.is_valid_color_value(value) then return nil end
    if type(value) == "string" then return value end

    -- Hyprland's legacy numeric colors use ARGB. Convert to the explicit
    -- rgba(RRGGBBAA) string form before writing snapshots back through Lua.
    local argb = math.floor(value)
    local alpha = math.floor(argb / 0x1000000) % 0x100
    local red = math.floor(argb / 0x10000) % 0x100
    local green = math.floor(argb / 0x100) % 0x100
    local blue = argb % 0x100
    return string.format("rgba(%02x%02x%02x%02x)", red, green, blue, alpha)
end

function M.is_compatible_config_value(path, actual, expected)
    if M.is_color_path(path) then
        return M.is_valid_color_value(actual)
    end
    if M.is_font_weight_path(path) then
        return M.is_valid_font_weight(actual)
    end
    if type(actual) ~= type(expected) then return false end
    if type(actual) == "number" then
        return actual == actual and actual ~= math.huge and actual ~= -math.huge
    end
    return true
end

function M.is_font_weight_path(path)
    if type(path) ~= "string" then return false end
    local normalized = path:gsub("^appearance%.", "")
    return FONT_WEIGHT_PATHS[normalized] == true
end

-- Hyprland 0.57's font_weight option accepts named presets or integer
-- weights from 100 through 1000. hl.get_config() may expose the resolved
-- integer even when the config was originally written as "normal".
function M.is_valid_font_weight(value)
    if type(value) == "string" then
        return FONT_WEIGHT_PRESETS[value] == true
    end
    if type(value) ~= "number" or value ~= value
        or value == math.huge or value == -math.huge then
        return false
    end
    return value % 1 == 0 and value >= 100 and value <= 1000
end

for _, theme_id in ipairs(theme_registry.names()) do
    local theme = theme_registry.get(theme_id)
    profiles_by_name[theme_id] = {
        name = theme_id,
        label = theme.name,
        config = theme.appearance,
    }
end

local function normalize_color_leaves(node, prefix)
    for key, value in pairs(node) do
        local path = prefix == "" and tostring(key) or (prefix .. "." .. tostring(key))
        if type(value) == "table" then
            normalize_color_leaves(value, path)
        elseif M.is_color_path(path) then
            local normalized = M.normalize_color_value(value)
            if not normalized then
                return false, path .. " must be a valid Hyprland color value"
            end
            node[key] = normalized
        end
    end
    return true
end

function M.get_config(name)
    if type(name) ~= "string" then
        return nil, "Appearance name must be a string"
    end

    local profile = profiles_by_name[string.lower(name)]
    if not profile then
        return nil, "Unknown appearance: " .. name
    end

    -- Build a fresh, complete config without applying it. Snapshot fallback
    -- creation can therefore obtain the Normal preset without changing the
    -- user's currently active appearance.
    local config = deep_merge(deep_copy(appearance_defaults), profile.config)
    local colors_valid, color_error = normalize_color_leaves(config, "")
    if not colors_valid then return nil, color_error end

    -- Global policy: window shadows stay disabled for every appearance while
    -- retaining the baseline range/render settings for Custom snapshots.
    config.decoration.shadow = config.decoration.shadow or {}
    config.decoration.shadow.enabled = false
    return config, profile.label or profile.name
end

local function fill_missing(destination, source, path)
    path = path or "appearance"
    if type(destination) ~= "table" or type(source) ~= "table" then
        return false, path .. " must be a table"
    end

    for key, value in pairs(source) do
        local key_path = path .. "." .. tostring(key)
        local existing = destination[key]
        if type(value) == "table" then
            if existing ~= nil and type(existing) ~= "table" then
                return false, key_path .. " has conflicting types (expected "
                    .. type(existing) .. ", got table)"
            end
            if existing == nil then
                existing = {}
                destination[key] = existing
            end
            local valid, reason = fill_missing(existing, value, key_path)
            if not valid then return false, reason end
        else
            if existing ~= nil
                and not M.is_compatible_config_value(key_path, value, existing) then
                return false, key_path .. " has conflicting types (expected "
                    .. type(existing) .. ", got " .. type(value) .. ")"
            end
            if M.is_color_path(key_path) and not M.is_valid_color_value(value) then
                return false, key_path .. " must be a valid Hyprland color value"
            end
            if type(value) == "number"
                and (value ~= value or value == math.huge or value == -math.huge) then
                return false, key_path .. " must be a finite number"
            end
            if existing == nil then
                destination[key] = deep_copy(value)
            end
        end
    end

    return true
end

-- The snapshot schema is the union of the defaults and every discovered
-- theme. Build it once: theme files are immutable for this Hyprland session,
-- while each caller still receives its own copy for safe snapshot editing.
-- Reject cross-theme type conflicts now, rather than allowing a malformed
-- profile to fail later during a compositor update or custom snapshot restore.
local appearance_schema = deep_copy(appearance_defaults)
for _, theme_id in ipairs(theme_registry.names()) do
    local profile = profiles_by_name[theme_id]
    if profile then
        local valid, reason = fill_missing(appearance_schema, profile.config)
        if not valid then
            error("Invalid appearance in theme '" .. theme_id .. "': " .. reason)
        end
    end
end

function M.get_schema()
    return deep_copy(appearance_schema)
end

function M.apply(name)
    local config, label_or_error = M.get_config(name)
    if not config then
        return false, label_or_error
    end

    local ok, result = pcall(hl.config, config)
    if not ok then
        return false, tostring(result)
    end
    if result == false then
        return false, "Hyprland rejected appearance configuration for '" .. tostring(name) .. "'"
    end

    return true, label_or_error
end

function M.names()
    return theme_registry.names()
end

return M
