
local appearances = {

    -- 1. NORMAL
    {
        name = "Normal",
        config = {
            general = {
                border_size = 2,
                gaps_in = 2,
                gaps_out = 8,
            },
            decoration = {
                -- Lightweight Normal: preserve its animation profile while
                -- disabling compositor-heavy visual effects.
                active_opacity = 1.0,
                inactive_opacity = 1.0,
                fullscreen_opacity = 1.0,
                rounding = 8,
                rounding_power = 3,

                shadow = {
                    enabled = false,
                },

                glow = {
                    enabled = false,
                },

                motion_blur = {
                    enabled = false,
                },

                wobble = {
                    enabled = false,
                },

                blur = {
                    enabled = false,
                },
            },
        },
    },

    -- 2. PERFORMANCE
    {
        name = "Performance",
        config = {
            general = {
                border_size = 1,
                gaps_in = 0,
                gaps_out = 0,
            },
            decoration = {
                active_opacity = 1.0,
                inactive_opacity = 1.0,
                fullscreen_opacity = 1.0,

                rounding = 0,
                rounding_power = 2,

                shadow = {
                    enabled = false,
                    range = 0,
                    render_power = 1,
                },

                glow = {
                    enabled = false,
                },

                wobble = {
                    enabled = false,
                },

                motion_blur = {
                    enabled = false,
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
                    new_optimizations = true,
                    xray = false,
                    popups = false,
                    special = false,
                },
            },
        },
    },

    -- 3. SILK
    {
        name = "Silk",
        config = {
            general = {
                border_size = 2,
                gaps_in = 7,
                gaps_out = 11,
            },
            decoration = {
                wobble = {
                    enabled = false,
                },
                active_opacity = 0.92,
                inactive_opacity = 0.90,
                fullscreen_opacity = 1.0,
                rounding = 14,
                rounding_power = 4,

                shadow = {
                    enabled = false,
                },

                blur = {
                    enabled = true,
                    variant = "kawase",
                    size = 2,
                    passes = 1,
                    noise = 0.008,
                    contrast = 1.05,
                    brightness = 1.03,
                    vibrancy = 0.16,
                    vibrancy_darkness = 0.12,
                    ignore_opacity = false,
                    new_optimizations = true,
                    xray = false,
                    popups = false,
                    special = false,

                },
            },
        },
    },

    -- 4. RUSH
    {
        name = "Rush",
        config = {
            general = {
                border_size = 2,
                gaps_in = 9,
                gaps_out = 14,
            },
            decoration = {
                wobble = {
                    enabled = false,
                },
                active_opacity = 0.97,
                inactive_opacity = 0.95,
                fullscreen_opacity = 1.0,
                rounding = 14,
                rounding_power = 4,

                shadow = {
                    enabled = false,
                },

                blur = {
                    enabled = true,
                    variant = "aurora",
                    size = 5,
                    passes = 2,
                    noise = 0.018,
                    contrast = 1.18,
                    brightness = 1.08,
                    vibrancy = 0.62,
                    vibrancy_darkness = 0.30,
                    ignore_opacity = true,
                    new_optimizations = true,
                    xray = false,
                    popups = false,
                    special = false,

                    aurora = {
                        color1 = 0x00D5FFCC,
                        color2 = 0xB44AFFFF,
                        intensity = 0.48,
                        speed = 0.85,
                    },
                },
            },
        },
    },

    -- 5. LUMEN
    {
        name = "Lumen",
        config = {
            general = {
                border_size = 2,
                gaps_in = 5,
                gaps_out = 8,
            },
            decoration = {
                wobble = {
                    enabled = false,
                },
                active_opacity = 0.98,
                inactive_opacity = 0.96,
                fullscreen_opacity = 1.0,
                rounding = 8,
                rounding_power = 3,

                shadow = {
                    enabled = false,
                },

                blur = {
                    enabled = true,
                    variant = "kawase",
                    size = 3,
                    passes = 1,
                    noise = 0.008,
                    contrast = 1.10,
                    brightness = 1.08,
                    vibrancy = 0.25,
                    vibrancy_darkness = 0.12,
                    ignore_opacity = true,
                    new_optimizations = true,
                    xray = false,
                    popups = false,
                    special = false,
                },
            },
        },
    },

    -- 6. ARCTIC
    {
        name = "Arctic",
        config = {
            general = {
                border_size = 2,
                gaps_in = 6,
                gaps_out = 10,
            },
            decoration = {
                wobble = {
                    enabled = false,
                },
                active_opacity = 0.95,
                inactive_opacity = 0.93,
                fullscreen_opacity = 1.0,
                rounding = 16,
                rounding_power = 4,

                shadow = {
                    enabled = false,
                },

                blur = {
                    enabled = true,
                    variant = "frost",
                    size = 4,
                    passes = 2,
                    noise = 0.015,
                    contrast = 1.12,
                    brightness = 1.07,
                    vibrancy = 0.22,
                    vibrancy_darkness = 0.25,
                    ignore_opacity = true,
                    new_optimizations = true,
                    xray = false,
                    popups = false,
                    special = false,
                },
            },
        },
    },

    -- 7. JIGGLE
    {
        name = "Jiggle",
        config = {
            general = {
                border_size = 2,
                gaps_in = 8,
                gaps_out = 12,
            },
            decoration = {
                -- Native Hyprland Compiz-style elastic window deformation.
                -- Elastic spring with a stronger but controlled wobble.
                wobble = {
                    enabled = true,
                    mesh = 14,
                    stiffness = 160.0,
                    damping = 7.2,
                    mass = 1.2,
                    intensity = 0.40,
                    value_epsilon = 0.20,
                    velocity_epsilon = 1.6,
                },
                active_opacity = 0.96,
                inactive_opacity = 0.94,
                fullscreen_opacity = 1.0,
                rounding = 12,
                rounding_power = 4,

                shadow = {
                    enabled = false,
                },

                blur = {
                    enabled = true,
                    variant = "prism",
                    size = 3,
                    passes = 1,
                    noise = 0.012,
                    contrast = 1.10,
                    brightness = 1.06,
                    vibrancy = 0.38,
                    vibrancy_darkness = 0.18,
                    ignore_opacity = true,
                    new_optimizations = true,
                    xray = false,
                    popups = false,
                    special = false,

                    glass = {
                        refraction = 11.0,
                        roughness = 0.48,
                        size = 56.0,
                    },
                },
            },
        },
    },
}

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
    },
    decoration = {
        active_opacity = 1.0,
        inactive_opacity = 1.0,
        fullscreen_opacity = 1.0,
        rounding = 0,
        rounding_power = 2,
        shadow = {
            enabled = false,
            range = 0,
            render_power = 1,
        },
        glow = {
            enabled = false,
        },
        motion_blur = {
            enabled = false,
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
            new_optimizations = true,
            xray = false,
            popups = false,
            special = false,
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

local M = {}
local profiles_by_name = {}

for _, profile in ipairs(appearances) do
    profiles_by_name[string.lower(profile.name)] = profile
    if profile.label then
        profiles_by_name[string.lower(profile.label)] = profile
    end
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

    -- Global policy: window shadows stay disabled for every appearance.
    config.decoration.shadow = { enabled = false }
    return config, profile.label or profile.name
end

function M.apply(name)
    local config, label_or_error = M.get_config(name)
    if not config then
        return false, label_or_error
    end

    local ok, err = pcall(hl.config, config)
    if not ok then
        return false, tostring(err)
    end

    return true, label_or_error
end

function M.names()
    local result = {}
    for index, profile in ipairs(appearances) do
        result[index] = profile.label or profile.name
    end
    return result
end

return M
