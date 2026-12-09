-- ============================================================
-- SAKURA ANIMATION PROFILES
-- Hyprland 0.57+ Lua API
-- Profiles are applied by shortcuts_system.lua.
-- ============================================================

local M = {}

-- Window open/close style is stored directly inside each profile below.
-- This keeps a preset self-contained: curve, timing, leaf overrides and
-- window style can all be edited in one place.
--
-- To extend the system at runtime, register a curve with M.register_curve()
-- and then add a definition with M.register_profile(). New profiles append
-- to the cycle order automatically. For a profile shared with Win+N and
-- Win+Alt+N, also define its appearance counterpart in appearance.lua.

local function is_valid_window_animation_style(style)
    if type(style) ~= "string" then
        return false
    end

    if style == "slide" or style == "popin" or style == "gnomed" then
        return true
    end

    local slide_direction = style:match("^slide%s+(%a+)$")
    if slide_direction == "left" or slide_direction == "right"
        or slide_direction == "top" or slide_direction == "bottom" then
        return true
    end

    local popin_percent = style:match("^popin%s+(%d+)%%$")
    if popin_percent then
        local percent = tonumber(popin_percent)
        return percent ~= nil and percent >= 1 and percent <= 100
    end

    return false
end

-- ============================================================
-- GLOBAL WORKSPACE CONTROL
-- ============================================================
-- "vertical"   -> slidefadevert
-- "horizontal" -> slidefade
local WORKSPACE_DIRECTION = "vertical"

local function is_valid_direction(direction)
    return direction == "horizontal" or direction == "vertical"
end

assert(
    is_valid_direction(WORKSPACE_DIRECTION),
    'WORKSPACE_DIRECTION must be "horizontal" or "vertical"'
)

-- Workspace leaves all use one direction resolver. The style is generated
-- when a profile is applied, so every profile follows the same setting.
local window_leaves = {
    windows = true,
    windowsIn = true,
    windowsOut = true,
}

local workspace_leaves = {
    workspaces = true,
    workspacesIn = true,
    workspacesOut = true,
    specialWorkspace = true,
    specialWorkspaceIn = true,
    specialWorkspaceOut = true,
}

local function workspace_style(amount)
    local style = WORKSPACE_DIRECTION == "vertical" and "slidefadevert" or "slidefade"
    return style .. " " .. amount
end

-- Each appearance profile keeps its own spring parameters.
local function register_spring(name, stiffness, damping)
    hl.curve(name, {
        type = "spring",
        mass = 1.0,
        stiffness = stiffness,
        damping = damping,
    })
end

-- Custom curves are registered once when this module is required.
hl.curve("sakura_normal", {
    type = "bezier",
    points = { {0.22, 1.0}, {0.36, 1.0} },
})

-- Silk keeps its soft spring for window/layer motion, but uses a dedicated
-- ease-out curve for workspace transitions. This avoids the spring's long
-- settling tail while keeping the same easing at a 20% shorter duration (320 ms).
register_spring("sakura_silk", 180, 26)
hl.curve("sakura_silk_workspace", {
    type = "bezier",
    points = { {0.215, 0.61}, {0.355, 1.0} },
})

-- Rush: fast, controlled bezier motion with a crisp, energetic stop.
hl.curve("sakura_rush", {
    type = "bezier",
    points = { {0.16, 1.0}, {0.30, 1.0} },
})

-- Lumen: a gentle, polished curve with a measured start and soft finish.
-- Unlike Rush, it should feel composed rather than immediately accelerating.
hl.curve("sakura_lumen", {
    type = "bezier",
    points = { {0.25, 0.10}, {0.25, 1.0} },
})

-- Arctic: slightly overdamped and deliberately heavier, without becoming sluggish.
register_spring("sakura_arctic", 180, 27.5)

-- Jiggle: a more underdamped spring gives window movement a clearer elastic bounce.
register_spring("sakura_jiggle", 230, 20.5)

-- These are the animation leaves used by the current Hyprland animation tree.
local leaves = {
    "global",
    "windows", "windowsIn", "windowsOut", "windowsMove",
    "layers", "layersIn", "layersOut",
    "fade", "fadeIn", "fadeOut", "fadeSwitch", "fadeShadow",
    "fadeGlow", "fadeDim", "fadeLayers", "fadeLayersIn",
    "fadeLayersOut", "fadePopups", "fadePopupsIn", "fadePopupsOut",
    "fadeDpms",
    "border", "borderangle", "shadowangle", "glowangle",
    "workspaces", "workspacesIn", "workspacesOut",
    "specialWorkspace", "specialWorkspaceIn", "specialWorkspaceOut",
    "zoomFactor", "monitorAdded",
}

-- Animation speed is measured in deciseconds (1 = 100 ms).
-- workspace_distance is applied to every workspace leaf at runtime.
local profiles = {
    -- Performance disables every animation leaf explicitly.
    performance = {
        disabled = true,
        window_style = "popin 99%",
        settings = {},
    },

    normal = {
        window_style = "popin 99%",
        curve = "sakura_normal",
        kind = "bezier",
        speed = 3.0,
        workspace_distance = "12%",
        settings = {
            windows = { speed = 2.2 },
            windowsIn = { speed = 2.0 },
            windowsOut = { speed = 1.6 },
            windowsMove = { speed = 2.8 },
            layers = { speed = 3.2, style = "fade" },
            layersIn = { speed = 3.2, style = "fade" },
            layersOut = { speed = 2.6, style = "fade" },
            border = { speed = 2.3 },
            zoomFactor = { speed = 2.8 },
            monitorAdded = { speed = 3.5 },
        },
    },

    silk = {
        window_style = "slide",
        curve = "sakura_silk",
        kind = "spring",
        workspace_curve = "sakura_silk_workspace",
        speed = 3.2,
        workspace_distance = "14%",
        settings = {
            windows = { speed = 3.2 },
            windowsIn = { speed = 3.2 },
            windowsOut = { speed = 2.56 },
            windowsMove = { speed = 3.04 },
            layers = { speed = 3.2, style = "fade" },
            layersIn = { speed = 3.2, style = "fade" },
            layersOut = { speed = 2.56, style = "fade" },
            border = { speed = 2.24 },
            zoomFactor = { speed = 2.8 },
            monitorAdded = { speed = 3.04 },
        },
    },

    rush = {
        window_style = "gnomed",
        curve = "sakura_rush",
        kind = "bezier",
        -- Hyprland speed is a duration (deciseconds), so a slightly larger
        -- value makes the motion about 5-9% calmer without changing its curve.
        speed = 3.0,
        workspace_distance = "20%",
        settings = {
            windows = { speed = 3.2 },
            windowsIn = { speed = 3.2 },
            windowsOut = { speed = 2.6 },
            windowsMove = { speed = 2.8 },
            layers = { speed = 3.0, style = "slide bottom" },
            layersIn = { speed = 3.0, style = "slide bottom" },
            layersOut = { speed = 2.5, style = "slide bottom" },
            border = { speed = 2.1 },
            zoomFactor = { speed = 3.0 },
            monitorAdded = { speed = 3.4 },
        },
    },

    lumen = {
        window_style = "slide bottom",
        curve = "sakura_lumen",
        kind = "bezier",
        -- A little more time plus a softer curve makes Lumen feel graceful,
        -- not abrupt. Workspace travel distance remains unchanged.
        speed = 3.8,
        workspace_distance = "16%",
        settings = {
            windows = { speed = 4.1 },
            windowsIn = { speed = 4.1 },
            windowsOut = { speed = 3.4 },
            windowsMove = { speed = 3.5 },
            layers = { speed = 3.9, style = "fade" },
            layersIn = { speed = 3.9, style = "fade" },
            layersOut = { speed = 3.1, style = "fade" },
            border = { speed = 3.0 },
            zoomFactor = { speed = 3.5 },
            monitorAdded = { speed = 4.0 },
        },
    },

    arctic = {
        window_style = "slide right",
        curve = "sakura_arctic",
        kind = "spring",
        speed = 4.0,
        workspace_distance = "10%",
        settings = {
            windows = { speed = 4.1 },
            windowsIn = { speed = 4.1 },
            windowsOut = { speed = 3.3 },
            windowsMove = { speed = 3.7 },
            layers = { speed = 4.0, style = "slide bottom" },
            layersIn = { speed = 4.0, style = "slide bottom" },
            layersOut = { speed = 3.2, style = "slide bottom" },
            border = { speed = 2.8 },
            zoomFactor = { speed = 3.4 },
            monitorAdded = { speed = 3.8 },
        },
    },

    jiggle = {
        window_style = "popin 88%",
        curve = "sakura_jiggle",
        kind = "spring",
        speed = 3.4,
        workspace_distance = "22%",
        settings = {
            windows = { speed = 3.6 },
            windowsIn = { speed = 3.6 },
            windowsOut = { speed = 2.9 },
            windowsMove = { speed = 3.1 },
            layers = { speed = 3.5, style = "slide top" },
            layersIn = { speed = 3.5, style = "slide top" },
            layersOut = { speed = 2.8, style = "slide top" },
            border = { speed = 2.7 },
            zoomFactor = { speed = 3.4 },
            monitorAdded = { speed = 3.6 },
        },
    },
}

-- Keep the cycle order in one place. New presets added through
-- M.register_profile() are appended automatically.
local PROFILE_ORDER = {
    "normal",
    "silk",
    "lumen",
    "rush",
    "jiggle",
    "arctic",
    "performance",
}

local function profile_name_exists(name)
    for _, existing in ipairs(PROFILE_ORDER) do
        if existing == name then
            return true
        end
    end
    return false
end

local function validate_profile(name, profile)
    if type(name) ~= "string" or name == "" then
        return false, "Profile name must be a non-empty string"
    end
    if type(profile) ~= "table" then
        return false, "Profile definition must be a table"
    end
    if type(profile.settings) ~= "table" then
        return false, "Profile '" .. name .. "' must define a settings table"
    end
    if profile.disabled ~= true then
        if type(profile.curve) ~= "string" or profile.curve == "" then
            return false, "Profile '" .. name .. "' must define a curve"
        end
        if profile.kind ~= "spring" and profile.kind ~= "bezier" then
            return false, "Profile '" .. name .. "' kind must be 'spring' or 'bezier'"
        end
        if type(profile.speed) ~= "number" or profile.speed <= 0 then
            return false, "Profile '" .. name .. "' speed must be greater than zero"
        end
    end
    local style = profile.window_style or "slide"
    if not is_valid_window_animation_style(style) then
        return false, "Invalid window animation style for '" .. name .. "': " .. tostring(style)
    end
    return true
end

function M.register_profile(name, profile)
    if type(name) ~= "string" then
        return false, "Profile name must be a string"
    end
    name = string.lower(name)

    local valid, validation_error = validate_profile(name, profile)
    if not valid then
        return false, validation_error
    end

    profiles[name] = profile
    if not profile_name_exists(name) then
        table.insert(PROFILE_ORDER, name)
    end
    return true
end

-- Alias makes the intent clearer at call sites that create a new preset.
M.add_profile = M.register_profile

function M.names()
    local result = {}
    for index, name in ipairs(PROFILE_ORDER) do
        result[index] = name
    end
    return result
end

function M.has(name)
    return type(name) == "string" and profiles[string.lower(name)] ~= nil
end

function M.get(name)
    if type(name) ~= "string" then
        return nil
    end
    return profiles[string.lower(name)]
end

function M.register_curve(name, definition)
    if type(name) ~= "string" or name == "" then
        return false, "Curve name must be a non-empty string"
    end
    if type(definition) ~= "table" then
        return false, "Curve definition must be a table"
    end
    local ok, err = pcall(hl.curve, name, definition)
    if not ok then
        return false, tostring(err)
    end
    return true
end

-- Validate built-in presets at load time too; this catches mistakes before a
-- hotkey tries to apply a broken profile.
for name, profile in pairs(profiles) do
    local valid, validation_error = validate_profile(name, profile)
    assert(valid, validation_error)
    if not profile_name_exists(name) then
        table.insert(PROFILE_ORDER, name)
    end
end

local function apply_leaf(leaf, profile, override, profile_name)
    local settings = override or {}

    -- Disabled profiles must not pass speed=0: Hyprland rejects
    -- non-positive speeds. Only leaf and enabled=false are required.
    if profile.disabled then
        hl.animation({
            leaf = leaf,
            enabled = false,
        })
        return
    end

    local args = {
        leaf = leaf,
        enabled = true,
        speed = settings.speed or profile.speed,
    }

    -- Workspace motion can use a dedicated curve without changing the
    -- profile's window/layer motion. Silk uses this to avoid a spring tail
    -- during workspace changes while keeping its original duration.
    if workspace_leaves[leaf] and profile.workspace_curve then
        args.bezier = profile.workspace_curve
    else
        args[profile.kind] = profile.curve
    end

    -- Always derive workspace direction here, not while building the profile
    -- table. Every profile follows the same horizontal/vertical selection.
    if workspace_leaves[leaf] then
        args.style = workspace_style(profile.workspace_distance or "12%")
    elseif window_leaves[leaf] then
        -- Resolve the style from the profile itself; no separate style map
        -- needs to be updated when a preset is added.
        local style = profile.window_style or "slide"
        if not is_valid_window_animation_style(style) then
            error("Invalid window animation style for profile '" .. tostring(profile_name) .. "': " .. tostring(style))
        end
        args.style = style
    elseif settings.style then
        args.style = settings.style
    end

    hl.animation(args)
end

function M.set_workspace_direction(direction)
    if type(direction) ~= "string" then
        return false, "Workspace direction must be a string"
    end

    direction = string.lower(direction)
    if not is_valid_direction(direction) then
        return false, 'Workspace direction must be "horizontal" or "vertical"'
    end

    WORKSPACE_DIRECTION = direction
    return true
end

function M.get_workspace_direction()
    return WORKSPACE_DIRECTION
end

function M.apply(name, direction)
    if type(name) ~= "string" then
        return false, "Animation profile name must be a string"
    end

    if direction ~= nil then
        local direction_ok, direction_err = M.set_workspace_direction(direction)
        if not direction_ok then
            return false, direction_err
        end
    end

    name = string.lower(name)

    local profile = profiles[name]
    if not profile then
        return false, "Unknown animation profile: " .. name
    end

    -- Apply a root default, then explicitly set every leaf. This prevents
    -- styles and speeds from a previously active profile from leaking over.
    local ok, err = pcall(function()
        apply_leaf("global", profile, nil, name)

        for _, leaf in ipairs(leaves) do
            if leaf ~= "global" then
                local is_angle_leaf =
                    leaf == "borderangle" or leaf == "shadowangle" or leaf == "glowangle"
                local is_shadow_fade = leaf == "fadeShadow"

                -- Shadows are disabled globally, so do not animate their fade
                -- or angle leaves in any appearance profile. Also avoid
                -- continuous angle loops that can waste GPU/battery.
                if is_angle_leaf or is_shadow_fade then
                    hl.animation({ leaf = leaf, enabled = false })
                else
                    apply_leaf(leaf, profile, profile.settings[leaf], name)
                end
            end
        end
    end)

    if not ok then
        return false, tostring(err)
    end

    return true
end

return M
