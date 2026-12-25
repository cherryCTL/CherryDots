-- ============================================================
-- NUMBERED CUSTOM PROFILES
-- Each Save creates custom_N.lua under hypr_dots/profiles/custom/.
-- Profiles are appended after every built-in theme in the unified Win+N cycle.
-- ============================================================

local vars = require("hypr_dots.variables")
local paths = require("hypr_dots.paths")
local animation_profiles = require("hypr_dots.animations")
local appearance_profiles = require("hypr_dots.appearance")
local profile_switcher = require("hypr_dots.profile_switcher")
local notifications = require("hypr_dots.notifications")
local register_bind = require("hypr_dots.shortcut_keys").register
local bind_appearance = register_bind

local M = {}

local SNAPSHOT_VERSION = 1
local PROFILE_DIRECTORY = paths.custom_profiles
local LEGACY_SNAPSHOT_PATH = paths.hypr .. "/custom_apreance.lua"
local MIGRATION_MARKER_PATH = PROFILE_DIRECTORY .. "/.legacy_migration_done"
local profile_names = {}
local largest_profile_number = 0

local function shell_quote(value)
    return "'" .. tostring(value):gsub("'", "'\\''") .. "'"
end

local function directory_exists(path)
    -- On Linux, opening "directory/." read-only verifies that the path is an
    -- existing directory without spawning mkdir on every Hyprland reload.
    -- This also avoids interpreting os.execute's host-dependent return tuple
    -- when the directory is already present.
    local handle = io.open(path .. "/.", "r")
    if not handle then return false end
    handle:close()
    return true
end

local function execute_succeeded(command)
    local call_ok, status, reason, code = pcall(os.execute, command)
    if not call_ok then
        return false, tostring(status)
    end

    -- Lua 5.1/LuaJIT commonly returns a numeric status. Lua 5.2+ returns
    -- true, "exit", 0. Some embedded hosts return nil, "exit", 0 even when
    -- the child exited successfully, so accept the explicit zero exit code.
    if status == true or status == 0 or code == 0 then
        return true
    end

    return false, table.concat({
        "status=" .. tostring(status),
        "reason=" .. tostring(reason),
        "code=" .. tostring(code),
    }, ", ")
end

local function ensure_profile_directory()
    if directory_exists(PROFILE_DIRECTORY) then
        return true
    end

    local command = "mkdir -p -- " .. shell_quote(PROFILE_DIRECTORY)
    local created, command_error = execute_succeeded(command)

    -- Another process may have created the directory between the first check
    -- and mkdir. Verify the final filesystem state rather than trusting only
    -- the platform-specific os.execute return shape.
    if directory_exists(PROFILE_DIRECTORY) then
        return true
    end

    if not created then
        return false, "Could not create hypr_dots/profiles/custom directory ("
            .. tostring(command_error) .. ")"
    end

    return false, "mkdir reported success, but the Custom profile directory is still missing"
end

local function profile_path(profile_name)
    if type(profile_name) ~= "string" or not profile_name:match("^custom_%d+$") then
        return nil, "Invalid custom profile name"
    end
    return PROFILE_DIRECTORY .. "/" .. profile_name .. ".lua"
end

local function custom_name_less(left, right)
    local left_digits = left:match("(%d+)$") or "0"
    local right_digits = right:match("(%d+)$") or "0"
    if #left_digits ~= #right_digits then
        return #left_digits < #right_digits
    end
    return left_digits < right_digits
end

local function list_profile_names()
    local command = "find " .. shell_quote(PROFILE_DIRECTORY)
        .. " -maxdepth 1 -type f -name 'custom_*.lua' -print 2>/dev/null"
    local pipe, open_error = io.popen(command, "r")
    if not pipe then
        return nil, "Could not scan custom profiles: " .. tostring(open_error)
    end

    local found = {}
    for path in pipe:lines() do
        local name = path:match("([^/]+)%.lua$")
        if name and name:match("^custom_%d+$") then
            found[#found + 1] = name
        end
    end

    -- As in theme_registry.lua, tolerate ECHILD from the embedded Lua host:
    -- the directory stream has already reached EOF, and an empty custom folder
    -- is a valid first-run state.
    local close_call_ok, close_ok, close_reason, close_code = pcall(pipe.close, pipe)
    local scan_succeeded = close_call_ok
        and (close_ok == true or close_ok == 0 or close_code == 0)
    local child_already_reaped = close_call_ok
        and tostring(close_reason):lower():find("no child process", 1, true) ~= nil
    if not scan_succeeded and not child_already_reaped then
        return nil, "Could not finish scanning custom profiles ("
            .. tostring(close_reason) .. ": " .. tostring(close_code) .. ")"
    end

    table.sort(found, custom_name_less)
    return found
end

local function set_profile_names(names)
    profile_names = {}
    largest_profile_number = 0
    for _, name in ipairs(names or {}) do
        if type(name) == "string" and name:match("^custom_%d+$") then
            profile_names[#profile_names + 1] = name
            local digits = name:match("(%d+)$") or "0"
            local number = tonumber(digits)
            if number and number == number and number < 9007199254740991
                and number > largest_profile_number then
                largest_profile_number = number
            end
        end
    end
    table.sort(profile_names, custom_name_less)
    return profile_switcher.set_custom_profiles(profile_names) == true
end

local function next_profile_name()
    local number = largest_profile_number + 1
    local candidate = "custom_" .. tostring(number)
    local target_path = PROFILE_DIRECTORY .. "/" .. candidate .. ".lua"

    -- Also protect against a profile file added externally after startup.
    while true do
        local existing = io.open(target_path, "r")
        if not existing then break end
        existing:close()
        number = number + 1
        candidate = "custom_" .. tostring(number)
        target_path = PROFILE_DIRECTORY .. "/" .. candidate .. ".lua"
    end
    return candidate
end

local function notify(message, icon, timeout)
    notifications.show(message, icon or "info", timeout or 2200)
end

local function deep_copy(value)
    if type(value) ~= "table" then return value end
    local copy = {}
    for key, nested_value in pairs(value) do
        copy[key] = deep_copy(nested_value)
    end
    return copy
end

local CSS_GAP_SIDES = { top = true, left = true, right = true, bottom = true }

local function is_css_gap_path(path)
    return path == "general.gaps_in" or path == "general.gaps_out"
        or path == "appearance.general.gaps_in" or path == "appearance.general.gaps_out"
end

local function validate_css_gaps(value, path)
    if type(value) ~= "table" then
        return nil, path .. " must be a side-gap table"
    end

    local result, count = {}, 0
    for side, side_value in pairs(value) do
        if type(side) ~= "string" or not CSS_GAP_SIDES[side] then
            return nil, path .. " contains an unknown gap side"
        end
        if type(side_value) ~= "number" or side_value ~= side_value
            or side_value == math.huge or side_value == -math.huge then
            return nil, path .. " has an invalid " .. side .. " gap"
        end
        result[side] = side_value
        count = count + 1
    end
    if count == 0 then
        return nil, path .. " must define at least one gap side"
    end
    return result
end

local function complete_config_tree(template, source, prefix)
    if type(template) ~= "table" then
        return nil, "Appearance schema is not a table"
    end
    if source ~= nil and type(source) ~= "table" then
        return nil, (prefix ~= "" and prefix or "appearance") .. " must be a table"
    end

    prefix = prefix or ""
    source = source or {}
    local result = {}
    for key, default_value in pairs(template) do
        local path = prefix == "" and tostring(key) or (prefix .. "." .. tostring(key))
        local source_value = source[key]
        if type(default_value) == "table" then
            if source_value ~= nil and type(source_value) ~= "table" then
                return nil, path .. " must be a table"
            end
            local child, child_error = complete_config_tree(default_value, source_value, path)
            if not child then return nil, child_error end
            result[key] = child
        elseif source_value == nil then
            -- Numeric hl.get_config() representations of blur.variant are not
            -- stable/portable snapshot values. New snapshots omit this field,
            -- and completing them must preserve the live variant rather than
            -- silently inserting the schema default. Older snapshots that
            -- contain a string variant still pass through the normal branch.
            if path ~= "decoration.blur.variant" and path ~= "appearance.decoration.blur.variant" then
                result[key] = deep_copy(default_value)
            end
        else
            if is_css_gap_path(path) and type(source_value) == "table" then
                local normalized, gap_error = validate_css_gaps(source_value, path)
                if not normalized then return nil, gap_error end
                result[key] = normalized
            elseif appearance_profiles.is_font_weight_path(path) then
                if not appearance_profiles.is_valid_font_weight(source_value) then
                    return nil, path .. " must be a valid Hyprland font_weight (preset or integer 100-1000)"
                end
                result[key] = deep_copy(source_value)
            elseif appearance_profiles.is_color_path(path) then
                local normalized = appearance_profiles.normalize_color_value(source_value)
                if not normalized then
                    return nil, path .. " must be a valid Hyprland color value"
                end
                result[key] = normalized
            else
                if type(source_value) ~= type(default_value) then
                    return nil, path .. " must be a " .. type(default_value)
                end
                if type(source_value) == "number"
                    and (source_value ~= source_value or source_value == math.huge or source_value == -math.huge) then
                    return nil, path .. " must be a finite number"
                end
                result[key] = deep_copy(source_value)
            end
        end
    end
    return result
end

-- Only settings owned by this configuration's appearance/profile system are
-- captured. No unrelated Hyprland settings (input, monitors, binds, etc.) are
-- read or overwritten by this snapshot module.
local CAPTURE_TEMPLATE = appearance_profiles.get_schema()

local function read_config_tree(template, prefix)
    local result = {}
    for key, default_value in pairs(template) do
        local path = prefix == "" and tostring(key) or (prefix .. "." .. tostring(key))
        if type(default_value) == "table" then
            local child, child_error = read_config_tree(default_value, path)
            if not child then return nil, child_error end
            result[key] = child
        elseif path == "decoration.blur.variant" then
            -- Do not snapshot the ambiguous enum returned by some Hyprland
            -- 0.57 builds. The save/apply flow does not need to alter this
            -- setting; omitting it preserves the user's currently active blur.
        else
            local ok, value = pcall(hl.get_config, path)
            if not ok then
                return nil, "Could not read Hyprland config field '" .. path .. "': " .. tostring(value)
            end
            if value == nil then
                result[key] = deep_copy(default_value)
            elseif is_css_gap_path(path) and type(value) == "table" then
                local normalized, gap_error = validate_css_gaps(value, path)
                if not normalized then return nil, gap_error end
                result[key] = normalized
            elseif appearance_profiles.is_font_weight_path(path) then
                if not appearance_profiles.is_valid_font_weight(value) then
                    return nil, "Hyprland config field '" .. path .. "' returned an invalid font_weight value"
                end
                result[key] = deep_copy(value)
            elseif appearance_profiles.is_color_path(path) then
                local normalized = appearance_profiles.normalize_color_value(value)
                if not normalized then
                    return nil, "Hyprland config field '" .. path .. "' returned an invalid color value"
                end
                result[key] = normalized
            else
                if type(value) ~= type(default_value) then
                    return nil, "Hyprland config field '" .. path .. "' returned "
                        .. type(value) .. "; expected " .. type(default_value)
                end
                if type(value) == "number"
                    and (value ~= value or value == math.huge or value == -math.huge) then
                    return nil, "Hyprland config field '" .. path .. "' returned a non-finite number"
                end
                result[key] = deep_copy(value)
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

    if type(unified) ~= "string" or type(appearance) ~= "string"
        or type(animation) ~= "string" or type(workspace_direction) ~= "string" then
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
    if not profiles then return nil, profile_error end
    local animation_data = animation_profiles.get_current_snapshot_data()
    if type(animation_data) ~= "table" then
        return nil, "Could not capture the active animation profile"
    end

    local appearance_snapshot, appearance_error = read_config_tree(CAPTURE_TEMPLATE, "")
    if not appearance_snapshot then
        return nil, appearance_error or "Could not capture the active appearance"
    end

    return {
        version = SNAPSHOT_VERSION,
        kind = "custom",
        appearance = appearance_snapshot,
        animation_data = animation_data,
        profiles = profiles,
    }
end

local function serialize_key(key)
    if type(key) == "string" then
        if key:match("^[%a_][%w_]*$") then
            return key
        end
        return "[" .. string.format("%q", key) .. "]"
    end

    -- Theme animation curves are stored as dense arrays, so snapshots must
    -- preserve their positive integer indices as valid Lua table keys.
    if type(key) == "number" and key >= 1 and key % 1 == 0
        and key < math.huge then
        return "[" .. tostring(key) .. "]"
    end

    error("Snapshot table keys must be strings or positive integer indices")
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

local function write_snapshot(profile_name, snapshot)
    local target_path, path_error = profile_path(profile_name)
    if not target_path then return false, path_error end

    local existing = io.open(target_path, "r")
    if existing then
        existing:close()
        return false, "Refusing to overwrite existing profile: " .. profile_name
    end

    local ok, serialized = pcall(serialize_value, snapshot, 0)
    if not ok then return false, tostring(serialized) end

    local temporary_path = target_path .. ".tmp"
    local file, open_error = io.open(temporary_path, "w")
    if not file then return false, tostring(open_error) end

    local write_ok, write_error = file:write(
        "-- Generated numbered custom profile. Do not edit while Hyprland is running.\n"
        .. "return " .. serialized .. "\n"
    )
    if not write_ok then
        file:close()
        os.remove(temporary_path)
        return false, tostring(write_error or "Could not write custom profile")
    end

    local close_ok, close_error = file:close()
    if close_ok == nil then
        os.remove(temporary_path)
        return false, tostring(close_error or "Could not close custom profile")
    end

    local rename_ok, rename_error = os.rename(temporary_path, target_path)
    if not rename_ok then
        os.remove(temporary_path)
        return false, tostring(rename_error or "Could not replace custom profile")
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

    -- Accept the old single-profile marker while also validating numbered
    -- profiles found in hypr_dots/profiles/custom.
    local known_unified_profiles = { custom = true }
    for _, name in ipairs(profile_switcher.names()) do
        known_unified_profiles[string.lower(name)] = true
    end

    if not known_unified_profiles[string.lower(profiles.unified)] then
        return false, "The saved custom profile is not registered"
    end

    -- New snapshots carry their animation profile and curves with them. This
    -- keeps saved profiles independent from later edits/removal of a theme.
    if snapshot.animation_data ~= nil then
        local animation_valid, animation_error =
            animation_profiles.validate_snapshot_data(snapshot.animation_data)
        if not animation_valid then return false, animation_error end
    elseif not animation_profiles.has(profiles.animation) then
        -- Older snapshots did not embed animation data, so they still need the
        -- referenced built-in animation profile to be present.
        return false, "The saved animation profile no longer exists in the current configuration"
    end

    return true
end

local function load_snapshot_file(path)
    local chunk, load_error
    if _VERSION == "Lua 5.1" then
        chunk, load_error = loadfile(path)
        if chunk and type(setfenv) == "function" then setfenv(chunk, {}) end
    else
        chunk, load_error = loadfile(path, "t", {})
    end
    if not chunk then return nil, load_error or "Profile file does not exist" end

    local ok, snapshot = pcall(chunk)
    if not ok then return nil, "Could not read custom profile: " .. tostring(snapshot) end
    local valid, validation_error = validate_snapshot(snapshot)
    if not valid then return nil, validation_error end
    local complete_appearance, appearance_error = complete_config_tree(
        CAPTURE_TEMPLATE,
        snapshot.appearance,
        "appearance"
    )
    if not complete_appearance then
        return nil, "Custom appearance contains invalid values: " .. tostring(appearance_error)
    end
    snapshot.appearance = complete_appearance

    -- The appearance snapshot is self-contained. If its original theme was
    -- removed, use the first remaining built-in only as the partial-cycle
    -- cursor; do not replace the saved appearance values.
    local appearance_names = appearance_profiles.names()
    local appearance_exists = false
    for _, name in ipairs(appearance_names) do
        if string.lower(name) == string.lower(snapshot.profiles.appearance) then
            appearance_exists = true
            break
        end
    end
    if not appearance_exists then
        snapshot.profiles.appearance = appearance_names[1]
    end

    local animation_names = animation_profiles.names()
    if not animation_profiles.has(snapshot.profiles.animation) then
        snapshot.profiles.animation = animation_names[1]
    end
    if not snapshot.animation_data then
        snapshot.animation_data = animation_profiles.get_snapshot_data(snapshot.profiles.animation)
    end
    if not snapshot.animation_data then
        return nil, "No available animation data could be resolved for this custom profile"
    end
    return snapshot
end

local function read_snapshot(profile_name)
    local target_path, path_error = profile_path(profile_name)
    if not target_path then return nil, path_error end
    return load_snapshot_file(target_path)
end

local function build_fallback_snapshot()
    local theme_names = appearance_profiles.names()
    local fallback_name = "normal"
    local has_normal = false
    for _, name in ipairs(theme_names) do
        if string.lower(name) == "normal" then
            has_normal = true
            break
        end
    end
    if not has_normal then fallback_name = theme_names[1] end
    if not fallback_name then
        return nil, "No appearance themes are available for the fallback profile"
    end

    local fallback_appearance, appearance_error = appearance_profiles.get_config(fallback_name)
    if type(fallback_appearance) ~= "table" then
        return nil, appearance_error or "Could not build the fallback appearance preset"
    end

    local animation_name = animation_profiles.has(fallback_name)
        and fallback_name or animation_profiles.names()[1]
    local animation_data = animation_profiles.get_snapshot_data(animation_name)
    if not animation_data then
        return nil, "No animation profile is available for the fallback snapshot"
    end

    local workspace_direction = animation_profiles.get_workspace_direction()
    if workspace_direction ~= "horizontal" and workspace_direction ~= "vertical" then
        workspace_direction = "vertical"
    end

    local complete_fallback_appearance, complete_error = complete_config_tree(
        CAPTURE_TEMPLATE,
        fallback_appearance,
        "appearance"
    )
    if not complete_fallback_appearance then
        return nil, "Could not complete fallback appearance: " .. tostring(complete_error)
    end

    return {
        version = SNAPSHOT_VERSION,
        kind = "custom",
        appearance = complete_fallback_appearance,
        animation_data = animation_data,
        profiles = {
            unified = fallback_name,
            appearance = fallback_name,
            animation = animation_name,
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
    if snapshot.kind ~= nil or not appearance_profiles.get_config("normal") then
        return false
    end

    local profiles = snapshot.profiles or {}
    if string.lower(profiles.unified or "") ~= "normal"
        or string.lower(profiles.appearance or "") ~= "normal"
        or string.lower(profiles.animation or "") ~= "normal" then
        return false
    end

    local normal_snapshot = build_fallback_snapshot()
    if not normal_snapshot then
        return false
    end

    local normal_animation = animation_profiles.get("normal")
    local normal_direction = type(normal_animation) == "table"
        and normal_animation.workspace_direction or "vertical"
    if profiles.workspace_direction ~= normal_direction then
        return false
    end

    return values_equal(snapshot.appearance, normal_snapshot.appearance)
end

local function custom_preset_is_active(snapshot)
    local current, capture_error = capture_current_snapshot()
    if not current then
        return nil, capture_error
    end

    -- The unified cursor is navigation state; visual equality is based on
    -- the live appearance, underlying built-in profiles and workspace motion.
    return values_equal(current.appearance, snapshot.appearance)
        and values_equal(current.animation_data, snapshot.animation_data)
        and current.profiles.appearance == snapshot.profiles.appearance
        and current.profiles.animation == snapshot.profiles.animation
        and current.profiles.workspace_direction == snapshot.profiles.workspace_direction
end

-- Apply a validated snapshot and synchronize the profile cursors. The normal
-- Custom-cycle path requires a rollback snapshot; Save & Apply may proceed
-- without one only when capture failed and a built-in fallback was saved.
local function apply_saved_animation(snapshot)
    if type(snapshot.animation_data) == "table" then
        return animation_profiles.apply_snapshot(
            snapshot.animation_data,
            snapshot.profiles.workspace_direction,
            snapshot.animation_data.source or snapshot.profiles.animation
        )
    end
    return animation_profiles.apply(
        snapshot.profiles.animation,
        snapshot.profiles.workspace_direction
    )
end

local function restore_previous_snapshot(snapshot)
    if type(snapshot) ~= "table" then
        return false, "No previous snapshot is available for rollback"
    end

    local failures = {}
    local config_call_ok, config_result = pcall(hl.config, deep_copy(snapshot.appearance))
    if not config_call_ok then
        failures[#failures + 1] = "appearance API error: " .. tostring(config_result)
    elseif config_result == false then
        failures[#failures + 1] = "Hyprland rejected the previous appearance"
    end

    local animation_call_ok, animation_result, animation_error
    if type(snapshot.animation_data) == "table" then
        animation_call_ok, animation_result, animation_error = pcall(
            animation_profiles.apply_snapshot,
            snapshot.animation_data,
            snapshot.profiles.workspace_direction,
            snapshot.animation_data.source or snapshot.profiles.animation
        )
    else
        animation_call_ok, animation_result, animation_error = pcall(
            animation_profiles.apply,
            snapshot.profiles.animation,
            snapshot.profiles.workspace_direction
        )
    end

    if not animation_call_ok then
        failures[#failures + 1] = "animation API error: " .. tostring(animation_result)
    elseif animation_result ~= true then
        failures[#failures + 1] = "animation rollback failed: " .. tostring(animation_error or animation_result)
    end

    if #failures > 0 then
        return false, table.concat(failures, "; ")
    end
    return true
end

local function rollback_detail(snapshot)
    local restored, restore_error = restore_previous_snapshot(snapshot)
    if restored then return nil end
    return "rollback also failed: " .. tostring(restore_error)
end

local function apply_snapshot(snapshot, unified_cursor_name, allow_without_rollback)
    local previous_snapshot, capture_error = capture_current_snapshot()
    if not previous_snapshot and not allow_without_rollback then
        return false, "Could not read current appearance: " .. tostring(capture_error)
    end

    local previous_profiles = previous_snapshot and previous_snapshot.profiles

    local animation_ok, animation_error = apply_saved_animation(snapshot)
    if not animation_ok then
        local rollback_error = previous_snapshot and rollback_detail(previous_snapshot) or nil
        return false, "Could not restore animation: " .. tostring(animation_error)
            .. (rollback_error and ("; " .. rollback_error) or "")
    end

    local config_ok, config_result = pcall(hl.config, deep_copy(snapshot.appearance))
    if not config_ok or config_result == false then
        local rollback_error = previous_snapshot and rollback_detail(previous_snapshot) or nil
        local detail = config_ok and "Hyprland rejected saved appearance" or config_result
        return false, "Could not restore appearance: " .. tostring(detail)
            .. (rollback_error and ("; " .. rollback_error) or "")
    end

    local selected_unified = unified_cursor_name or snapshot.profiles.unified
    local sync_ok, sync_error = profile_switcher.sync_custom_profiles(
        selected_unified,
        snapshot.profiles.appearance,
        snapshot.profiles.animation
    )

    if not sync_ok then
        local rollback_error
        if previous_snapshot then
            rollback_error = rollback_detail(previous_snapshot)
            local sync_call_ok, sync_restored, sync_restore_error = pcall(
                profile_switcher.sync_custom_profiles,
                previous_profiles.unified,
                previous_profiles.appearance,
                previous_profiles.animation
            )
            if not sync_call_ok or sync_restored ~= true then
                local detail = sync_call_ok and sync_restore_error or sync_restored
                rollback_error = (rollback_error and (rollback_error .. "; ") or "")
                    .. "profile cursor rollback failed: " .. tostring(detail)
            end
        end
        return false, "Could not synchronize profile state: " .. tostring(sync_error)
            .. (rollback_error and ("; " .. rollback_error) or "")
    end

    return true
end

local function build_and_write_current_snapshot()
    local profile_name = next_profile_name()
    local snapshot, capture_error = capture_current_snapshot()
    local used_fallback = false

    if not snapshot then
        local fallback, fallback_error = build_fallback_snapshot()
        if not fallback then
            return nil, nil, false,
                "Could not build built-in fallback: " .. tostring(fallback_error)
        end
        snapshot = fallback
        used_fallback = true
    end

    -- The unified cursor stored in a numbered snapshot always points to the
    -- file being created, while its appearance/animation cursors retain the
    -- real built-in profiles from the captured desktop state.
    snapshot.profiles.unified = profile_name

    local write_ok, write_error = write_snapshot(profile_name, snapshot)
    if not write_ok then
        return nil, nil, used_fallback,
            "Could not save " .. profile_name .. ": " .. tostring(write_error)
    end

    local updated = {}
    for index, name in ipairs(profile_names) do
        updated[index] = name
    end
    updated[#updated + 1] = profile_name
    set_profile_names(updated)
    return snapshot, profile_name, used_fallback, capture_error
end

-- MainMod+Shift+B creates a new file every time; existing profiles are kept.
function M.save_and_apply()
    if profile_switcher.is_appearance_locked() then
        profile_switcher.notify_appearance_locked()
        return false, "Appearance is locked by Power Saver"
    end

    local refreshed, refresh_error = M.refresh(true)
    if not refreshed then
        notify("Could not refresh saved profiles: " .. tostring(refresh_error), "err", 4000)
        return false, refresh_error
    end

    local snapshot, profile_name, used_fallback, detail = build_and_write_current_snapshot()
    if not snapshot then
        notify(tostring(detail), "err", 4000)
        return false, detail
    end

    local applied, apply_error
    if used_fallback then
        -- Live settings could not be captured. Apply the built-in fallback so
        -- the new profile actually takes effect instead of merely saving it.
        applied, apply_error = apply_snapshot(snapshot, profile_name, true)
    else
        -- The normal path snapshots the settings that are already active.
        -- Re-applying 100+ config values and every animation leaf would do the
        -- same work again and can cause a needless visual refresh. Just move
        -- the unified cycle cursor onto the new file while retaining the two
        -- real built-in cursors captured in the snapshot.
        applied, apply_error = profile_switcher.sync_custom_profiles(
            profile_name,
            snapshot.profiles.appearance,
            snapshot.profiles.animation
        )
    end

    if not applied then
        notify(
            profile_name .. " was saved, but could not be activated\n" .. tostring(apply_error),
            "err",
            4200
        )
        return false, apply_error
    end

    if used_fallback then
        notify(
            profile_name .. " saved using a built-in fallback and applied\n"
                .. tostring(detail or "Live profile state unavailable"),
            "warn",
            4200
        )
    else
        notify(
            profile_name .. " saved; current appearance and animation were already active\n"
                .. "Animation: " .. snapshot.profiles.animation
                .. "  ·  Appearance: " .. snapshot.profiles.appearance,
            "info",
            3000
        )
    end
    return true
end

-- Called by the unified profile cycle when custom_N is selected.
function M.apply(profile_name)
    if profile_switcher.is_appearance_locked() then
        profile_switcher.notify_appearance_locked()
        return false, "Appearance is locked by Power Saver"
    end

    local snapshot, read_error = read_snapshot(profile_name)
    if not snapshot then
        notify(
            "Could not load " .. tostring(profile_name) .. ": " .. tostring(read_error),
            "err",
            4000
        )
        return false, read_error
    end

    local applied, apply_error = apply_snapshot(snapshot, profile_name, false)
    if not applied then
        notify("Could not restore " .. profile_name .. ": " .. tostring(apply_error), "err", 4000)
        return false, apply_error
    end

    notify(
        profile_name .. " applied\n"
            .. "Animation: " .. snapshot.profiles.animation,
        "info",
        2800
    )
    return true
end

function M.names()
    local result = {}
    for index, name in ipairs(profile_names) do result[index] = name end
    return result
end

function M.show_help()
    local refreshed, refresh_error = M.refresh(true)
    if not refreshed then
        notify("Could not refresh saved profiles: " .. tostring(refresh_error), "err", 4000)
        return false, refresh_error
    end

    local selected = profile_switcher.current_profile()
    local lines = {
        "Saved custom profiles: " .. tostring(#profile_names),
        "Selected profile: " .. tostring(selected),
    }
    if #profile_names == 0 then
        lines[#lines + 1] = "No custom profiles saved yet."
    else
        lines[#lines + 1] = table.concat(profile_names, "  ·  ")
    end
    lines[#lines + 1] = vars.mainMod .. " + SHIFT + B  Save a new custom_N profile"
    lines[#lines + 1] = vars.mainMod .. " + N / SHIFT + N  Cycle all themes and saved profiles"
    lines[#lines + 1] = vars.mainMod .. " + B  Show this list"

    local selected_snapshot = selected and selected:match("^custom_%d+$")
        and read_snapshot(selected) or nil
    if selected_snapshot then
        local active, active_error = custom_preset_is_active(selected_snapshot)
        if active == nil then
            lines[#lines + 1] = "Selected profile status: UNKNOWN (" .. tostring(active_error) .. ")"
        else
            lines[#lines + 1] = "Selected profile status: " .. (active and "ACTIVE" or "INACTIVE")
        end
    end

    notify(table.concat(lines, "\n"), "info", 7000)
end

local function migration_marker_exists()
    local marker = io.open(MIGRATION_MARKER_PATH, "r")
    if not marker then return false end
    marker:close()
    return true
end

local function write_migration_marker()
    local marker, marker_error = io.open(MIGRATION_MARKER_PATH, "w")
    if not marker then
        return false, marker_error
    end
    local ok, write_error = marker:write("legacy custom profile migration checked\n")
    local close_ok, close_error = marker:close()
    if not ok then return false, write_error end
    if close_ok == nil then return false, close_error end
    return true
end

local function migrate_legacy_snapshot_if_needed()
    if migration_marker_exists() then return false end

    local legacy_file = io.open(LEGACY_SNAPSHOT_PATH, "r")
    if not legacy_file then return false end
    legacy_file:close()

    -- If numbered profiles already exist, they supersede the legacy single
    -- snapshot. Mark that decision so deleting all numbered profiles later
    -- does not unexpectedly resurrect the old backup on the next launch.
    if #profile_names > 0 then
        local marked, marker_error = write_migration_marker()
        if not marked then
            notify("Could not record legacy migration state: " .. tostring(marker_error), "warn", 3500)
        end
        return false
    end

    local legacy_snapshot, legacy_error = load_snapshot_file(LEGACY_SNAPSHOT_PATH)
    if not legacy_snapshot then
        -- Keep the old file untouched and allow a later retry after fixing it.
        notify("Legacy custom appearance was not migrated: " .. tostring(legacy_error), "warn", 4500)
        return false
    end
    if is_legacy_normal_placeholder(legacy_snapshot) then
        write_migration_marker()
        return false
    end

    local migrated_name = "custom_1"
    legacy_snapshot.kind = "custom"
    legacy_snapshot.profiles.unified = migrated_name
    local ok, write_error = write_snapshot(migrated_name, legacy_snapshot)
    if not ok then
        notify("Could not migrate legacy custom appearance: " .. tostring(write_error), "err", 4500)
        return false
    end

    local marked, marker_error = write_migration_marker()
    if not marked then
        notify("Legacy profile migrated, but migration marker could not be written: "
            .. tostring(marker_error), "warn", 3500)
    end

    -- The legacy file remains as a backup; the numbered copy is active.
    notify("Legacy Custom profile migrated to custom_1 (original kept as backup)", "info", 4000)
    return true
end

local function load_saved_profiles()
    local ready, directory_error = ensure_profile_directory()
    if not ready then
        notify(directory_error, "err", 4500)
        return
    end

    -- Seed the in-memory list at startup. Full snapshots remain lazily
    -- validated when selected; the list itself is refreshed on N/B/save actions.
    local names, scan_error = list_profile_names()
    if not names then
        notify(scan_error or "Could not list saved custom profiles", "err", 4500)
        return
    end
    set_profile_names(names)

    if migrate_legacy_snapshot_if_needed() then
        local updated = {}
        for index, name in ipairs(profile_names) do updated[index] = name end
        updated[#updated + 1] = "custom_1"
        set_profile_names(updated)
    end
end

-- Refresh numbered snapshots from disk on demand. This detects external
-- additions/deletions without a polling timer or idle CPU cost.
function M.refresh(silent)
    local ready, directory_error = ensure_profile_directory()
    if not ready then
        if not silent then notify(directory_error, "err", 4000) end
        return false, directory_error
    end

    local names, scan_error = list_profile_names()
    if not names then
        local message = scan_error or "Could not list saved custom profiles"
        if not silent then notify(message, "err", 4000) end
        return false, message
    end

    local changed = set_profile_names(names)
    return true, changed, #profile_names
end

load_saved_profiles()

bind_appearance(vars.mainMod .. " + SHIFT + B", function()
    M.save_and_apply()
end)

bind_appearance(vars.mainMod .. " + B", function()
    M.show_help()
end)

return M
