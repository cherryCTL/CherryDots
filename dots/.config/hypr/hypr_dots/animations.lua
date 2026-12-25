-- ============================================================
-- SAKURA ANIMATION PROFILES
-- Hyprland 0.57+ Lua API
-- Per-theme animation data lives in profiles/*.lua; this module validates and
-- applies those definitions to Hyprland's animation leaves.
-- ============================================================

local M = {}

local function deep_copy(value)
    if type(value) ~= "table" then return value end
    local copy = {}
    for key, nested_value in pairs(value) do
        copy[key] = deep_copy(nested_value)
    end
    return copy
end

local function deep_equal(left, right)
    if type(left) ~= type(right) then return false end
    if type(left) ~= "table" then return left == right end
    for key, value in pairs(left) do
        if not deep_equal(value, right[key]) then return false end
    end
    for key in pairs(right) do
        if left[key] == nil then return false end
    end
    return true
end

local registered_curve_definitions = {}

local function is_dense_array(value)
    if type(value) ~= "table" then return false end
    local count, maximum = 0, 0
    for key in pairs(value) do
        if type(key) ~= "number" or key < 1 or key % 1 ~= 0 then
            return false
        end
        count = count + 1
        if key > maximum then maximum = key end
    end
    return count == maximum
end

local function validate_curve_definitions(curves, profile_name)
    if curves ~= nil and not is_dense_array(curves) then
        return false, "Curve definitions for animation profile " .. tostring(profile_name)
            .. " must be a dense array"
    end

    local seen = {}
    for _, curve in ipairs(curves or {}) do
        if type(curve) ~= "table" or type(curve.name) ~= "string"
            or curve.name == "" or type(curve.definition) ~= "table" then
            return false, "Invalid curve definition in animation profile " .. tostring(profile_name)
        end
        if seen[curve.name] then
            return false, "Duplicate curve name '" .. curve.name
                .. "' in animation profile " .. tostring(profile_name)
        end
        seen[curve.name] = true
    end
    return true
end

local function ensure_curves_registered(curves, profile_name)
    local valid, validation_error = validate_curve_definitions(curves, profile_name)
    if not valid then return false, validation_error end

    -- Definitions are registered on first use, not for every theme at startup.
    -- Only the currently applied profile needs curves installed in Hyprland.
    for _, curve in ipairs(curves or {}) do
        if not deep_equal(registered_curve_definitions[curve.name], curve.definition) then
            local ok, result = pcall(hl.curve, curve.name, curve.definition)
            if not ok or result == false then
                local detail = ok and "Hyprland rejected the curve definition" or result
                return false, "Could not register curve '" .. curve.name .. "': " .. tostring(detail)
            end
            registered_curve_definitions[curve.name] = deep_copy(curve.definition)
        end
    end
    return true
end

-- Window open/close style is stored directly inside each profile below.
-- This keeps a preset self-contained: curve, timing, leaf overrides and
-- window style can all be edited in one place.
--
-- To add or edit a visual preset, create/edit one file in profiles/.
-- Each file owns its appearance values, animation values and custom curves.
-- The registry discovers files once at startup; reload Hyprland after changes.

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
-- WORKSPACE DIRECTION RESOLUTION
-- ============================================================
-- "vertical"   -> slidefadevert
-- "horizontal" -> slidefade
-- The default is only a backward-compatibility fallback. Every built-in
-- profile owns its direction in profiles/<name>.lua; this module tracks the
-- active value only so snapshots and rollback can restore it exactly.
local DEFAULT_WORKSPACE_DIRECTION = "vertical"
local current_workspace_direction = DEFAULT_WORKSPACE_DIRECTION

local function is_valid_direction(direction)
    return direction == "horizontal" or direction == "vertical"
end

assert(
    is_valid_direction(DEFAULT_WORKSPACE_DIRECTION),
    'DEFAULT_WORKSPACE_DIRECTION must be "horizontal" or "vertical"'
)

-- Workspace leaves share one formatter, but each profile supplies its own
-- direction when applied.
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

local function workspace_style(amount, direction)
    local style = direction == "vertical" and "slidefadevert" or "slidefade"
    return style .. " " .. amount
end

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

local valid_leaf_names = {}
for _, leaf in ipairs(leaves) do
    valid_leaf_names[leaf] = true
end

local function is_finite_positive_number(value)
    return type(value) == "number"
        and value == value
        and value ~= math.huge
        and value ~= -math.huge
        and value > 0
end

local function is_valid_workspace_distance(value)
    if type(value) ~= "string" then return false end
    local numeric = value:match("^(%d+%.?%d*)%%$")
    local amount = numeric and tonumber(numeric) or nil
    return amount ~= nil and amount == amount
        and amount ~= math.huge and amount > 0
end

-- Animation speed is measured in deciseconds (1 = 100 ms).
-- Theme files are the only source of profile definitions and their curves.
local theme_registry = require("hypr_dots.theme_registry")
local profiles = {}
local profile_curves = {}
local PROFILE_ORDER = {}
local current_profile_name = nil
local current_profile_data = nil
local current_profile_curves = {}
local current_profile_state_unknown = false

local function invalidate_current_profile_state()
    current_profile_name = nil
    current_profile_data = nil
    current_profile_curves = {}
    current_profile_state_unknown = true
end

for _, theme_id in ipairs(theme_registry.names()) do
    local theme = theme_registry.get(theme_id)
    if type(theme.animation) ~= "table" then
        error("Theme '" .. theme_id .. "' is missing its animation table")
    end

    profiles[theme_id] = theme.animation
    profile_curves[theme_id] = theme.curves or {}
    PROFILE_ORDER[#PROFILE_ORDER + 1] = theme_id

    local curves_valid, curve_error = validate_curve_definitions(theme.curves or {}, theme_id)
    if not curves_valid then
        error("Theme '" .. theme_id .. "': " .. tostring(curve_error))
    end
end

local function profile_name_exists(name)
    for _, existing in ipairs(PROFILE_ORDER) do
        if existing == name then
            return true
        end
    end
    return false
end

local function get_curve_definition(name, profile_curves)
    if type(name) ~= "string" or name == "" then return nil end
    if registered_curve_definitions[name] then
        return registered_curve_definitions[name]
    end
    for _, curve in ipairs(profile_curves or {}) do
        if type(curve) == "table" and curve.name == name
            and type(curve.definition) == "table" then
            return curve.definition
        end
    end
    return nil
end

local function curve_is_available(name, profile_curves)
    return get_curve_definition(name, profile_curves) ~= nil
end

local function validate_profile(name, profile, available_curves)
    if type(name) ~= "string" or name == "" then
        return false, "Profile name must be a non-empty string"
    end
    if type(profile) ~= "table" then
        return false, "Profile definition must be a table"
    end
    if profile.disabled ~= nil and type(profile.disabled) ~= "boolean" then
        return false, "Profile '" .. name .. "' disabled must be a boolean"
    end
    if type(profile.settings) ~= "table" then
        return false, "Profile '" .. name .. "' must define a settings table"
    end
    if profile.workspace_direction ~= nil and not is_valid_direction(profile.workspace_direction) then
        return false, "Profile '" .. name .. "' workspace_direction must be 'horizontal' or 'vertical'"
    end
    if profile.disabled ~= true then
        if type(profile.curve) ~= "string" or profile.curve == "" then
            return false, "Profile '" .. name .. "' must define a curve"
        end
        if not curve_is_available(profile.curve, available_curves) then
            return false, "Profile '" .. name .. "' references an undefined curve: " .. profile.curve
        end
        if profile.kind ~= "spring" and profile.kind ~= "bezier" then
            return false, "Profile '" .. name .. "' kind must be 'spring' or 'bezier'"
        end
        if not is_finite_positive_number(profile.speed) then
            return false, "Profile '" .. name .. "' speed must be a finite number greater than zero"
        end
    end

    if profile.workspace_distance ~= nil
        and not is_valid_workspace_distance(profile.workspace_distance) then
        return false, "Profile '" .. name .. "' workspace_distance must be a positive percentage string"
    end
    if profile.workspace_curve ~= nil then
        if type(profile.workspace_curve) ~= "string" or profile.workspace_curve == "" then
            return false, "Profile '" .. name .. "' workspace_curve must be a non-empty string"
        end
        if not curve_is_available(profile.workspace_curve, available_curves) then
            return false, "Profile '" .. name .. "' references an undefined workspace curve: "
                .. profile.workspace_curve
        end
    end

    local style = profile.window_style or "slide"
    if not is_valid_window_animation_style(style) then
        return false, "Invalid window animation style for '" .. name .. "': " .. tostring(style)
    end

    for leaf, override in pairs(profile.settings) do
        if not valid_leaf_names[leaf] then
            return false, "Profile '" .. name .. "' contains an unknown animation leaf: " .. tostring(leaf)
        end
        if type(override) ~= "table" then
            return false, "Profile '" .. name .. "' settings for '" .. leaf .. "' must be a table"
        end
        if override.speed ~= nil and not is_finite_positive_number(override.speed) then
            return false, "Profile '" .. name .. "' speed override for '" .. leaf .. "' must be finite and greater than zero"
        end
        if override.style ~= nil and (type(override.style) ~= "string" or override.style == "") then
            return false, "Profile '" .. name .. "' style override for '" .. leaf .. "' must be a non-empty string"
        end

        -- A leaf may use its own curve family (for example, spring windows
        -- with bezier workspace transitions). Require kind+curve together so
        -- a name can never accidentally be sent through the wrong Hyprland API.
        if (override.kind == nil) ~= (override.curve == nil) then
            return false, "Profile '" .. name .. "' settings for '" .. leaf
                .. "' must define kind and curve together"
        end
        if override.kind ~= nil then
            if override.kind ~= "spring" and override.kind ~= "bezier" then
                return false, "Profile '" .. name .. "' kind override for '" .. leaf
                    .. "' must be 'spring' or 'bezier'"
            end
            if type(override.curve) ~= "string" or override.curve == ""
                or not curve_is_available(override.curve, available_curves) then
                return false, "Profile '" .. name .. "' references an undefined curve override for '"
                    .. leaf .. "': " .. tostring(override.curve)
            end
            local definition = get_curve_definition(override.curve, available_curves)
            if type(definition) ~= "table" or definition.type ~= override.kind then
                return false, "Profile '" .. name .. "' curve override for '" .. leaf
                    .. "' does not match kind '" .. override.kind .. "'"
            end
        end
    end

    return true
end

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

-- Return a self-contained copy of a theme's animation data. Numbered custom
-- profiles store this payload so their motion survives later theme deletion.
function M.get_snapshot_data(name)
    if type(name) ~= "string" then return nil end
    name = string.lower(name)
    local profile = profiles[name]
    if not profile then return nil end
    return {
        profile = deep_copy(profile),
        curves = deep_copy(profile_curves[name] or {}),
        source = name,
    }
end

function M.get_current_snapshot_data()
    -- A failed animation application plus a failed rollback means the live
    -- compositor tree no longer matches any known snapshot. Do not fabricate
    -- a snapshot from the first built-in profile in that state.
    if current_profile_state_unknown then return nil end
    if type(current_profile_data) ~= "table" then
        local names = M.names()
        return names[1] and M.get_snapshot_data(names[1]) or nil
    end
    return {
        profile = deep_copy(current_profile_data),
        curves = deep_copy(current_profile_curves or {}),
        source = current_profile_name,
    }
end

function M.validate_snapshot_data(data)
    if type(data) ~= "table" or type(data.profile) ~= "table" then
        return false, "Animation snapshot is missing its profile data"
    end
    if data.curves ~= nil and not is_dense_array(data.curves) then
        return false, "Animation snapshot curves must be a dense array"
    end

    -- Validate the curve container before resolving profile references. This
    -- keeps malformed persisted snapshots from throwing inside ipairs().
    local valid, validation_error = validate_profile("custom_snapshot", data.profile, data.curves)
    if not valid then return false, validation_error end

    local seen_curve_names = {}
    for index, curve in ipairs(data.curves or {}) do
        if type(curve) ~= "table" or type(curve.name) ~= "string"
            or curve.name == "" or type(curve.definition) ~= "table" then
            return false, "Animation snapshot contains an invalid curve at index " .. tostring(index)
        end
        if seen_curve_names[curve.name] then
            return false, "Animation snapshot contains duplicate curve name: " .. curve.name
        end
        seen_curve_names[curve.name] = true
    end
    return true
end


-- Validate built-in presets at load time too; this catches mistakes before a
-- hotkey tries to apply a broken profile.
for name, profile in pairs(profiles) do
    local valid, validation_error = validate_profile(name, profile, profile_curves[name])
    assert(valid, validation_error)
    if not profile_name_exists(name) then
        table.insert(PROFILE_ORDER, name)
    end
end

local function apply_animation(args, leaf)
    local result = hl.animation(args)
    if result == false then
        error("Hyprland rejected animation leaf '" .. tostring(leaf) .. "'", 2)
    end
end

local function apply_leaf(leaf, profile, override, profile_name, workspace_direction)
    local settings = override or {}

    -- Disabled profiles must not pass speed=0: Hyprland rejects
    -- non-positive speeds. Only leaf and enabled=false are required.
    if profile.disabled then
        apply_animation({
            leaf = leaf,
            enabled = false,
        }, leaf)
        return
    end

    local args = {
        leaf = leaf,
        enabled = true,
        speed = settings.speed or profile.speed,
    }

    -- Leaf-specific kind/curve overrides allow presets to reproduce mixed
    -- animation trees (for example CachyOS uses spring windows but bezier
    -- workspaces). Otherwise retain the profile-wide curve and the optional
    -- dedicated workspace curve used by existing themes such as Silk.
    if settings.kind ~= nil and settings.curve ~= nil then
        args[settings.kind] = settings.curve
    elseif workspace_leaves[leaf] and profile.workspace_curve then
        args.bezier = profile.workspace_curve
    else
        args[profile.kind] = profile.curve
    end

    -- Workspace style overrides take precedence over the project's automatic
    -- directional slidefade style. This preserves upstream styles such as
    -- CachyOS' plain slide transitions without changing existing themes.
    if workspace_leaves[leaf] then
        args.style = settings.style or workspace_style(
            profile.workspace_distance or "12%", workspace_direction
        )
    elseif window_leaves[leaf] then
        -- Resolve the style from the profile itself; no separate style map
        -- needs to be updated when a preset is added.
        local style = settings.style or profile.window_style or "slide"
        if not is_valid_window_animation_style(style) then
            error("Invalid window animation style for profile '" .. tostring(profile_name) .. "': " .. tostring(style))
        end
        args.style = style
    elseif settings.style then
        args.style = settings.style
    end

    apply_animation(args, leaf)
end

function M.get_workspace_direction()
    return current_workspace_direction
end

local function apply_profile_settings(name, profile, direction)
    -- Apply a root default, then explicitly set every leaf. This prevents
    -- styles and speeds from a previously active profile from leaking over.
    apply_leaf("global", profile, nil, name, direction)

    for _, leaf in ipairs(leaves) do
        if leaf ~= "global" then
            local is_angle_leaf =
                leaf == "borderangle" or leaf == "shadowangle" or leaf == "glowangle"
            local is_shadow_fade = leaf == "fadeShadow"

            -- Shadows are disabled globally, so do not animate their fade
            -- or angle leaves in any appearance profile. Also avoid
            -- continuous angle loops that can waste GPU/battery.
            if is_angle_leaf or is_shadow_fade then
                apply_animation({ leaf = leaf, enabled = false }, leaf)
            else
                apply_leaf(leaf, profile, profile.settings[leaf], name, direction)
            end
        end
    end
end

local function apply_profile_data(name, profile, direction, curves)
    local valid, validation_error = validate_profile(name, profile, curves)
    if not valid then return false, validation_error end

    local next_direction = direction or profile.workspace_direction or current_workspace_direction
        or DEFAULT_WORKSPACE_DIRECTION
    if not is_valid_direction(next_direction) then
        return false, 'Workspace direction must be "horizontal" or "vertical"'
    end

    -- Re-applying an identical animation snapshot is a no-op. This is useful
    -- during startup power-profile synchronization and avoids dozens of
    -- unnecessary Hyprland leaf calls when Normal is already active.
    if type(current_profile_data) == "table"
        and current_workspace_direction == next_direction
        and deep_equal(current_profile_data, profile)
        and deep_equal(current_profile_curves or {}, curves or {}) then
        current_profile_name = tostring(name)
        return true
    end

    local previous_name = current_profile_name
    local previous_profile = type(current_profile_data) == "table"
        and deep_copy(current_profile_data) or nil
    local previous_curves = deep_copy(current_profile_curves or {})
    local previous_direction = current_workspace_direction

    -- Register only changed curve definitions. If a custom snapshot reuses a
    -- built-in curve name and a later curve in the same list fails, restore the
    -- curve set belonging to the currently active profile.
    local curves_ok, curve_error = ensure_curves_registered(curves, name)
    if not curves_ok then
        local curves_restored, restore_error = ensure_curves_registered(
            previous_curves,
            previous_name or "previous"
        )
        if not curves_restored then
            curve_error = tostring(curve_error) .. "; curve rollback failed: " .. tostring(restore_error)
            invalidate_current_profile_state()
        end
        return false, curve_error
    end

    -- Keep module state unchanged until every Hyprland leaf succeeds. If a
    -- mid-apply call fails, best-effort restore the previous animation tree.
    local ok, err = pcall(apply_profile_settings, name, profile, next_direction)
    if not ok then
        local rollback_error
        if previous_profile then
            -- A failed custom snapshot may have reused a curve name with a
            -- different definition. Restore the previous definitions before
            -- reapplying its leaves, otherwise the tree would roll back while
            -- still referencing the failed profile's curve data.
            local curves_restored, curves_restore_error = ensure_curves_registered(
                previous_curves,
                previous_name or "previous"
            )
            if not curves_restored then
                rollback_error = tostring(curves_restore_error)
            end

            local rollback_ok, rollback_result = pcall(
                apply_profile_settings,
                previous_name or "previous",
                previous_profile,
                previous_direction
            )
            if not rollback_ok then
                local apply_rollback_error = tostring(rollback_result)
                rollback_error = rollback_error
                    and (rollback_error .. "; " .. apply_rollback_error)
                    or apply_rollback_error
            end
        else
            rollback_error = "no previous animation snapshot was available for rollback"
        end

        if rollback_error then
            -- Never keep a cache entry for a tree that may now be partially
            -- applied. The next apply must write every leaf again, and snapshot
            -- capture must report unknown until that succeeds.
            invalidate_current_profile_state()
        end
        local message = tostring(err)
        if rollback_error then
            message = message .. "; animation rollback also failed: " .. rollback_error
        end
        return false, message
    end

    current_workspace_direction = next_direction
    current_profile_name = tostring(name)
    current_profile_data = deep_copy(profile)
    current_profile_curves = deep_copy(curves or {})
    current_profile_state_unknown = false
    return true
end

function M.apply(name, direction)
    if type(name) ~= "string" then
        return false, "Animation profile name must be a string"
    end
    name = string.lower(name)
    local profile = profiles[name]
    if not profile then
        return false, "Unknown animation profile: " .. name
    end
    return apply_profile_data(name, profile, direction, profile_curves[name])
end

function M.apply_snapshot(data, direction, label)
    local valid, validation_error = M.validate_snapshot_data(data)
    if not valid then return false, validation_error end
    return apply_profile_data(label or "custom_snapshot", data.profile, direction, data.curves)
end

return M
