-- ============================================================
-- CUSTOM APPEARANCE SNAPSHOT
-- Saves and restores the current live appearance without changing
-- the built-in appearance/animation profile definitions.
--
-- Shortcuts:
--   MainMod + Shift + B -> Save and apply the current Custom preset
--   MainMod + Ctrl + B  -> Clear the Custom preset (reset it to Normal)
--   MainMod + N         -> Select Custom from the unified preset cycle
--   MainMod + B         -> Show help and active-state information
-- ============================================================

local vars = require("hypr_dots.variables")
local animation_profiles = require("hypr_dots.animations")
local appearance_profiles = require("hypr_dots.appearance")
local profile_switcher = require("hypr_dots.profile_switcher")

local M = {}

local SNAPSHOT_VERSION = 1
local SNAPSHOT_FILENAME = "custom_apreance.lua"

local function get_snapshot_path()
    local config_home = os.getenv("XDG_CONFIG_HOME")
    if type(config_home) ~= "string" or config_home == "" then
        local home = os.getenv("HOME")
        if type(home) ~= "string" or home == "" then
            return nil, "HOME is not set"
        end
        config_home = home .. "/.config"
    end

    return config_home .. "/hypr/" .. SNAPSHOT_FILENAME
end

local SNAPSHOT_PATH, PATH_ERROR = get_snapshot_path()

local function notify(message, icon, timeout)
    hl.notification.create({
        text = message,
        timeout = timeout or 2200,
        icon = icon or "info",
        font_size = 16,
    })
end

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

local function complete_config_tree(template, source)
    local result = {}
    source = type(source) == "table" and source or {}

    for key, default_value in pairs(template) do
        local source_value = source[key]
        if type(default_value) == "table" then
            result[key] = complete_config_tree(default_value, source_value)
        elseif source_value ~= nil then
            result[key] = deep_copy(source_value)
        else
            result[key] = deep_copy(default_value)
        end
    end

    return result
end

-- Only settings owned by this configuration's appearance/profile system are
-- captured. No unrelated Hyprland settings (input, monitors, binds, etc.) are
-- read or overwritten by this snapshot module.
local CAPTURE_TEMPLATE = {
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
            aurora = {
                color1 = 0x00D5FFCC,
                color2 = 0xB44AFFFF,
                intensity = 0.48,
                speed = 0.85,
            },
            glass = {
                refraction = 11.0,
                roughness = 0.48,
                size = 56.0,
            },
        },
    },
}

local function read_config_tree(template, prefix)
    local result = {}

    for key, default_value in pairs(template) do
        local path = prefix == "" and tostring(key) or (prefix .. "." .. key)
        if type(default_value) == "table" then
            result[key] = read_config_tree(default_value, path)
        else
            local ok, value = pcall(hl.get_config, path)
            if ok and value ~= nil then
                result[key] = deep_copy(value)
            else
                result[key] = default_value
            end
        end
    end

    return result
end

local function current_profiles()
    local unified = profile_switcher.current_profile()
    local appearance = profile_switcher.current_appearance_profile()
    local animation = profile_switcher.current_animation_profile()
    local workspace_direction = animation_profiles.get_workspace_direction()

    if type(unified) ~= "string"
        or type(appearance) ~= "string"
        or type(animation) ~= "string"
        or type(workspace_direction) ~= "string" then
        return nil, "Could not read the active profile state"
    end

    return {
        unified = string.lower(unified),
        appearance = string.lower(appearance),
        animation = string.lower(animation),
        workspace_direction = workspace_direction,
    }
end

local function capture_current_snapshot()
    local profiles, profile_error = current_profiles()
    if not profiles then
        return nil, profile_error
    end

    local appearance = read_config_tree(CAPTURE_TEMPLATE, "")
    local blur = appearance.decoration and appearance.decoration.blur
    if blur then
        -- Keep variant-specific settings only when their matching blur mode is
        -- active. This avoids passing dormant Aurora/Prism options to other
        -- blur variants during restore.
        if blur.variant ~= "aurora" then
            blur.aurora = nil
        end
        if blur.variant ~= "prism" then
            blur.glass = nil
        end
    end

    return {
        version = SNAPSHOT_VERSION,
        kind = "custom",
        appearance = appearance,
        profiles = profiles,
    }
end

local function serialize_key(key)
    if type(key) ~= "string" then
        error("Snapshot table keys must be strings")
    end

    if key:match("^[%a_][%w_]*$") then
        return key
    end

    return "[" .. string.format("%q", key) .. "]"
end

local function serialize_value(value, depth)
    local value_type = type(value)

    if value_type == "string" then
        return string.format("%q", value)
    elseif value_type == "number" then
        if value ~= value or value == math.huge or value == -math.huge then
            error("Snapshot contains a non-finite number")
        end
        return string.format("%.17g", value)
    elseif value_type == "boolean" then
        return value and "true" or "false"
    elseif value_type ~= "table" then
        error("Unsupported snapshot value type: " .. value_type)
    end

    local keys = {}
    for key in pairs(value) do
        keys[#keys + 1] = key
    end
    table.sort(keys, function(a, b)
        return tostring(a) < tostring(b)
    end)

    if #keys == 0 then
        return "{}"
    end

    local indent = string.rep("    ", depth)
    local child_indent = string.rep("    ", depth + 1)
    local parts = { "{" }

    for _, key in ipairs(keys) do
        parts[#parts + 1] = "\n" .. child_indent
            .. serialize_key(key) .. " = "
            .. serialize_value(value[key], depth + 1) .. ","
    end

    parts[#parts + 1] = "\n" .. indent .. "}"
    return table.concat(parts)
end

local function write_snapshot(snapshot)
    if not SNAPSHOT_PATH then
        return false, PATH_ERROR or "Could not determine the snapshot path"
    end

    local ok, serialized = pcall(serialize_value, snapshot, 0)
    if not ok then
        return false, tostring(serialized)
    end

    local temporary_path = SNAPSHOT_PATH .. ".tmp"
    local file, open_error = io.open(temporary_path, "w")
    if not file then
        return false, tostring(open_error)
    end

    local write_ok, write_error = file:write(
        "-- Generated by hypr_dots.custom_appearance.lua. Do not edit while Hyprland is running.\n"
        .. "return " .. serialized .. "\n"
    )

    if not write_ok then
        file:close()
        os.remove(temporary_path)
        return false, tostring(write_error or "Could not write snapshot")
    end

    local close_ok, close_error = file:close()
    if close_ok == nil then
        os.remove(temporary_path)
        return false, tostring(close_error or "Could not close snapshot file")
    end

    local rename_ok, rename_error = os.rename(temporary_path, SNAPSHOT_PATH)
    if not rename_ok then
        os.remove(temporary_path)
        return false, tostring(rename_error or "Could not replace snapshot file")
    end

    return true
end

local function validate_snapshot(snapshot)
    if type(snapshot) ~= "table" or snapshot.version ~= SNAPSHOT_VERSION then
        return false, "Unsupported or invalid custom appearance file"
    end
    if snapshot.kind ~= nil and snapshot.kind ~= "custom" then
        return false, "Custom appearance file has an invalid preset marker"
    end

    if type(snapshot.appearance) ~= "table" or type(snapshot.profiles) ~= "table" then
        return false, "Custom appearance file is missing required data"
    end

    local profiles = snapshot.profiles
    if type(profiles.unified) ~= "string"
        or type(profiles.appearance) ~= "string"
        or type(profiles.animation) ~= "string" then
        return false, "Custom appearance file contains invalid profile names"
    end

    if profiles.workspace_direction ~= "horizontal"
        and profiles.workspace_direction ~= "vertical" then
        return false, "Custom appearance file contains an invalid workspace direction"
    end

    -- A snapshot can legitimately record the unified cursor as "custom".
    -- Validate that reserved virtual name even while it is currently disabled.
    local known_unified_profiles = { custom = true }
    for _, name in ipairs(profile_switcher.names()) do
        known_unified_profiles[string.lower(name)] = true
    end

    local known_appearance_profiles = {}
    for _, name in ipairs(appearance_profiles.names()) do
        known_appearance_profiles[string.lower(name)] = true
    end

    if not known_unified_profiles[string.lower(profiles.unified)]
        or not known_appearance_profiles[string.lower(profiles.appearance)]
        or not animation_profiles.has(profiles.animation) then
        return false, "The saved profile no longer exists in the current configuration"
    end

    return true
end

local function read_snapshot()
    if not SNAPSHOT_PATH then
        return nil, PATH_ERROR or "Could not determine the snapshot path"
    end

    local chunk, load_error
    if _VERSION == "Lua 5.1" then
        chunk, load_error = loadfile(SNAPSHOT_PATH)
        if chunk and type(setfenv) == "function" then
            -- Snapshot files contain data only; do not grant them access to
            -- the compositor's Lua globals while loading.
            setfenv(chunk, {})
        end
    else
        chunk, load_error = loadfile(SNAPSHOT_PATH, "t", {})
    end

    if not chunk then
        return nil, load_error or "No custom appearance has been saved yet"
    end

    local ok, snapshot = pcall(chunk)
    if not ok then
        return nil, "Could not read custom appearance: " .. tostring(snapshot)
    end

    local valid, validation_error = validate_snapshot(snapshot)
    if not valid then
        return nil, validation_error
    end

    return snapshot
end

-- Safe Normal fallback for a Save & Apply operation that cannot capture the
-- live profile state. It is never created during startup, clear, or cycling.
local function build_normal_snapshot()
    local normal_appearance, appearance_error = appearance_profiles.get_config("normal")
    if type(normal_appearance) ~= "table" then
        return nil, appearance_error or "Could not build the Normal appearance preset"
    end

    local workspace_direction = animation_profiles.get_workspace_direction()
    if workspace_direction ~= "horizontal" and workspace_direction ~= "vertical" then
        workspace_direction = "vertical"
    end

    local complete_normal_appearance = complete_config_tree(CAPTURE_TEMPLATE, normal_appearance)
    local normal_blur = complete_normal_appearance.decoration
        and complete_normal_appearance.decoration.blur
    if normal_blur then
        if normal_blur.variant ~= "aurora" then
            normal_blur.aurora = nil
        end
        if normal_blur.variant ~= "prism" then
            normal_blur.glass = nil
        end
    end

    return {
        version = SNAPSHOT_VERSION,
        kind = "custom",
        appearance = complete_normal_appearance,
        profiles = {
            unified = "normal",
            appearance = "normal",
            animation = "normal",
            workspace_direction = workspace_direction,
        },
    }
end

local function values_equal(left, right)
    if type(left) == "number" and type(right) == "number" then
        return math.abs(left - right) <= 0.000001
    end

    if type(left) ~= type(right) then
        return false
    end

    if type(left) ~= "table" then
        return left == right
    end

    for key, value in pairs(left) do
        if not values_equal(value, right[key]) then
            return false
        end
    end

    for key in pairs(right) do
        if left[key] == nil then
            return false
        end
    end

    return true
end

-- Previous releases represented "cleared" by writing a plain Normal
-- snapshot. Detect that legacy placeholder (no kind marker + untouched Normal
-- profile/config) as empty, while preserving all real legacy custom snapshots.
local function is_legacy_normal_placeholder(snapshot)
    if snapshot.kind ~= nil then
        return false
    end

    local profiles = snapshot.profiles or {}
    if string.lower(profiles.unified or "") ~= "normal"
        or string.lower(profiles.appearance or "") ~= "normal"
        or string.lower(profiles.animation or "") ~= "normal" then
        return false
    end

    local normal_snapshot = build_normal_snapshot()
    if not normal_snapshot then
        return false
    end

    return values_equal(snapshot.appearance, normal_snapshot.appearance)
end

local function read_custom_snapshot()
    local snapshot, read_error = read_snapshot()
    if not snapshot then
        return nil, read_error
    end

    if is_legacy_normal_placeholder(snapshot) then
        return nil, "Custom preset has not been saved yet"
    end

    return snapshot
end

local function custom_preset_is_active(snapshot)
    local current, capture_error = capture_current_snapshot()
    if not current then
        return nil, capture_error
    end

    -- The unified cursor is a navigation state, not an appearance setting.
    -- Selecting Custom changes that cursor to "custom", while the snapshot
    -- still records the profile that was selected when it was saved.
    return values_equal(current.appearance, snapshot.appearance)
        and current.profiles.appearance == snapshot.profiles.appearance
        and current.profiles.animation == snapshot.profiles.animation
        and current.profiles.workspace_direction == snapshot.profiles.workspace_direction
end

-- Apply a validated snapshot and synchronize the profile cursors. The normal
-- Custom-cycle path requires a rollback snapshot; Save & Apply may proceed
-- without one only when capture failed and the safe Normal fallback was saved.
local function apply_snapshot(snapshot, unified_cursor_name, allow_without_rollback)
    local previous_snapshot, capture_error = capture_current_snapshot()
    if not previous_snapshot and not allow_without_rollback then
        return false, "Could not read current appearance: " .. tostring(capture_error)
    end

    local previous_profiles = previous_snapshot and previous_snapshot.profiles

    local animation_ok, animation_error = animation_profiles.apply(
        snapshot.profiles.animation,
        snapshot.profiles.workspace_direction
    )
    if not animation_ok then
        if previous_profiles then
            pcall(animation_profiles.apply,
                previous_profiles.animation,
                previous_profiles.workspace_direction)
        end
        return false, "Could not restore animation: " .. tostring(animation_error)
    end

    local config_ok, config_error = pcall(hl.config, deep_copy(snapshot.appearance))
    if not config_ok then
        if previous_snapshot then
            pcall(hl.config, deep_copy(previous_snapshot.appearance))
        end
        if previous_profiles then
            pcall(animation_profiles.apply,
                previous_profiles.animation,
                previous_profiles.workspace_direction)
        end
        return false, "Could not restore appearance: " .. tostring(config_error)
    end

    local selected_unified = unified_cursor_name or snapshot.profiles.unified
    local sync_ok, sync_error = profile_switcher.sync_custom_profiles(
        selected_unified,
        snapshot.profiles.appearance,
        snapshot.profiles.animation
    )

    if not sync_ok then
        if previous_snapshot then
            pcall(hl.config, deep_copy(previous_snapshot.appearance))
        end
        if previous_profiles then
            pcall(animation_profiles.apply,
                previous_profiles.animation,
                previous_profiles.workspace_direction)
            pcall(profile_switcher.sync_custom_profiles,
                previous_profiles.unified,
                previous_profiles.appearance,
                previous_profiles.animation)
        end
        return false, "Could not synchronize profile state: " .. tostring(sync_error)
    end

    return true
end

-- Save the live state, falling back to the built-in Normal snapshot if live
-- profile state cannot be captured. The file is atomically replaced on success;
-- a failed write leaves the previous snapshot and availability unchanged.
local function build_and_write_current_snapshot()
    local snapshot, capture_error = capture_current_snapshot()
    local used_normal_fallback = false

    if not snapshot then
        local fallback, fallback_error = build_normal_snapshot()
        if not fallback then
            return nil, false, "Could not build Normal fallback: " .. tostring(fallback_error)
        end
        snapshot = fallback
        used_normal_fallback = true
    end

    local write_ok, write_error = write_snapshot(snapshot)
    if not write_ok then
        return nil, used_normal_fallback,
            "Could not save custom appearance: " .. tostring(write_error)
    end

    -- A valid, atomically written snapshot makes Custom selectable immediately.
    profile_switcher.set_custom_available(true)
    return snapshot, used_normal_fallback, capture_error
end

-- Super+Shift+B is a single Save & Apply action. On success it also moves the
-- unified profile cursor to Custom, so the next Super+N continues from there.
function M.save_and_apply()
    local snapshot, used_normal_fallback, detail = build_and_write_current_snapshot()
    if not snapshot then
        notify(tostring(detail), "err", 4000)
        return false
    end

    local applied, apply_error = apply_snapshot(snapshot, "custom", used_normal_fallback)
    if not applied then
        notify(
            "Custom preset was saved, but could not be applied\n" .. tostring(apply_error),
            "err",
            4200
        )
        return false
    end

    if used_normal_fallback then
        notify(
            "Custom could not capture the live state; Normal was saved and applied instead\n"
                .. tostring(detail or "Live profile state unavailable"),
            "warn",
            4200
        )
    else
        notify(
            "Custom appearance saved and applied\n"
                .. "Profile: " .. snapshot.profiles.unified
                .. "  ·  Animation: " .. snapshot.profiles.animation,
            "info",
            3000
        )
    end
    return true
end

-- Clearing Custom removes the snapshot entirely. The virtual preset is then
-- removed from the unified cycle until Save & Apply creates a valid snapshot.
-- The currently visible desktop appearance is intentionally left unchanged.
function M.clear()
    if not SNAPSHOT_PATH then
        notify("Could not clear Custom preset: " .. tostring(PATH_ERROR), "err", 4000)
        return false
    end

    local removed, remove_error = os.remove(SNAPSHOT_PATH)
    if not removed then
        -- os.remove reports an error for an already-missing file too. Treat
        -- that as an already-cleared state, but preserve genuine remove errors.
        local existing = io.open(SNAPSHOT_PATH, "r")
        if existing then
            existing:close()
            notify("Could not clear Custom preset: " .. tostring(remove_error), "err", 4000)
            return false
        end

        local message = string.lower(tostring(remove_error or ""))
        if not message:find("no such file", 1, true)
            and not message:find("not found", 1, true) then
            notify("Could not clear Custom preset: " .. tostring(remove_error), "err", 4000)
            return false
        end
    end

    -- Discard a leftover temporary write as well; the snapshot is now empty.
    os.remove(SNAPSHOT_PATH .. ".tmp")
    profile_switcher.set_custom_available(false)

    notify(
        "Custom preset cleared\n"
            .. "It is now excluded from the preset cycle. Current appearance is unchanged.",
        "info",
        3200
    )
    return true
end

-- Called by the unified Super+N cycle when its virtual Custom entry is selected.
-- A missing or invalid snapshot means Custom is unavailable; never auto-create
-- a Normal replacement while cycling or showing help.
function M.apply()
    local snapshot = read_custom_snapshot()
    if not snapshot then
        profile_switcher.set_custom_available(false)
        notify(
            "Custom preset is unavailable. Save it with " .. vars.mainMod .. " + SHIFT + B.",
            "warn",
            3600
        )
        return false
    end

    profile_switcher.set_custom_available(true)
    local applied, apply_error = apply_snapshot(snapshot, snapshot.profiles.unified, false)
    if not applied then
        notify("Could not restore Custom preset: " .. tostring(apply_error), "err", 4000)
        return false
    end

    notify(
        "Custom preset applied\n"
            .. "Animation: " .. snapshot.profiles.animation,
        "info",
        2800
    )
    return true
end

function M.show_help()
    -- Refresh the cached state only when the user explicitly asks for status;
    -- the normal SUPER+N cycle performs no disk I/O.
    local snapshot = read_custom_snapshot()
    profile_switcher.set_custom_available(snapshot ~= nil)
    local status

    if not snapshot then
        status = "Custom preset: UNAVAILABLE"
    else
        local active, active_error = custom_preset_is_active(snapshot)
        if active == nil then
            status = "Custom preset: UNKNOWN (" .. tostring(active_error) .. ")"
        elseif active then
            status = "Custom preset: ACTIVE"
        else
            status = "Custom preset: INACTIVE"
        end
    end

    notify(
        status
            .. "\n\n" .. vars.mainMod .. " + SHIFT + B  Save and apply Custom"
            .. "\n" .. vars.mainMod .. " + CTRL + B   Clear Custom (remove preset)"
            .. "\n" .. vars.mainMod .. " + N          Cycle presets (Custom after Performance)"
            .. "\n" .. vars.mainMod .. " + B          Show this help",
        "info",
        6000
    )
end

hl.bind(vars.mainMod .. " + SHIFT + B", function()
    M.save_and_apply()
end)

hl.bind(vars.mainMod .. " + CTRL + B", function()
    M.clear()
end)

hl.bind(vars.mainMod .. " + B", function()
    M.show_help()
end)

-- Startup only checks whether a valid snapshot already exists. Missing or
-- invalid means Custom starts disabled; nothing is created until Save & Apply.
local initial_snapshot = read_custom_snapshot()
profile_switcher.set_custom_available(initial_snapshot ~= nil)

return M
