-- ============================================================
-- SAKURA PROFILE SWITCHER
-- Keeps profile cycling and power-profile synchronization separate
-- from the system shortcut definitions and animation data itself.
-- ============================================================

local vars = require("hypr_dots.variables")
local notifications = require("hypr_dots.notifications")
local register_bind = require("hypr_dots.shortcut_keys").register
local bind_appearance = register_bind
local async_command = require("hypr_dots.async_command")
local appearance_profiles = require("hypr_dots.appearance")
local animation_profiles = require("hypr_dots.animations")

if type(appearance_profiles) ~= "table" or type(appearance_profiles.apply) ~= "function" then
    error("hypr_dots.appearance must return a module table with apply(name)")
end
if type(animation_profiles) ~= "table" or type(animation_profiles.apply) ~= "function" then
    error("hypr_dots.animations must return a module table with apply(name)")
end

-- Built-in themes are discovered and ordered once during module loading.
-- MainMod+N uses this cached list; custom snapshots are kept in a separate
-- cache and appended after every built-in theme, never after a named preset.
local builtin_profile_order = animation_profiles.names()
if type(builtin_profile_order) ~= "table" or #builtin_profile_order == 0 then
    error("hypr_dots.animations.names() must return the profile order")
end

local custom_profile_names = {}
local combined_profile_order = {}
local builtin_indexes = {}
local combined_indexes = {}

local function is_custom_profile(name)
    return type(name) == "string" and name:match("^custom_%d+$") ~= nil
end

local function custom_name_less(left, right)
    local left_digits = left:match("(%d+)$") or "0"
    local right_digits = right:match("(%d+)$") or "0"
    if #left_digits ~= #right_digits then
        return #left_digits < #right_digits
    end
    return left_digits < right_digits
end

local function rebuild_profile_order()
    combined_profile_order = {}
    builtin_indexes = {}
    combined_indexes = {}

    for index, name in ipairs(builtin_profile_order) do
        combined_profile_order[#combined_profile_order + 1] = name
        builtin_indexes[name] = index
        combined_indexes[name] = index
    end

    -- Custom snapshots are always after all discovered built-in profiles.
    for _, name in ipairs(custom_profile_names) do
        combined_profile_order[#combined_profile_order + 1] = name
        combined_indexes[name] = #combined_profile_order
    end
end

local function get_builtin_profile_order()
    return builtin_profile_order
end

local function get_profile_order()
    return combined_profile_order
end

local M = {}

-- Power Saver is a hard lock overlay, deliberately independent from every
-- profile file. It is applied directly by this module and cannot be changed
-- through profile cycling or live appearance shortcuts while active.
local appearance_locked = false
local appearance_overlay_applied = false
local active_power_profile = nil
local power_saver_restore_snapshot = nil
local last_locked_notice_at = 0

local LOW_POWER_APPEARANCE = {
    general = {
        border_size = 1,
        gaps_in = 0,
        gaps_out = 0,
        gaps_workspaces = 0,
    },
    render = {
        use_shader_blur_blend = false,
    },
    group = {
        groupbar = {
            blur = false,
        },
    },
    decoration = {
        active_opacity = 1.0,
        inactive_opacity = 1.0,
        fullscreen_opacity = 1.0,
        border_part_of_window = true,
        dim_inactive = false,
        dim_modal = false,
        dim_strength = 0.0,
        dim_special = 0.0,
        dim_around = 0.0,
        rounding = 0,
        shadow = { enabled = false },
        glow = { enabled = false },
        motion_blur = { enabled = false },
        wobble = { enabled = false },
        blur = {
            enabled = false,
            -- Do not set variant while blur is disabled. This preserves the
            -- user's active variant and avoids touching an enum whose
            -- hl.get_config representation can be numeric on some 0.57 builds.
            size = 1,
            passes = 1,
            noise = 0.0,
            contrast = 1.0,
            brightness = 1.0,
            vibrancy = 0.0,
            vibrancy_darkness = 0.0,
            xray = false,
            popups = false,
            special = false,
            proportional = false,
        },
    },
}

-- Disabled=true makes animations.lua switch every animation leaf off without
-- registering or reading any curve/prefix from profiles/*.lua.
local LOW_POWER_ANIMATION_SNAPSHOT = {
    profile = {
        disabled = true,
        workspace_direction = "vertical",
        window_style = "popin 99%",
        settings = {},
    },
    curves = {},
    source = "power_saver_lock",
}

local function deep_copy(value)
    if type(value) ~= "table" then return value end
    local copy = {}
    for key, nested in pairs(value) do copy[key] = deep_copy(nested) end
    return copy
end

local CSS_GAP_SIDES = { top = true, left = true, right = true, bottom = true }

local function is_css_gap_path(path)
    return path == "general.gaps_in" or path == "general.gaps_out"
end

local function validate_css_gaps(value, path)
    if type(value) ~= "table" then
        return nil, "Hyprland config field '" .. path .. "' must be a side-gap table"
    end

    local result, count = {}, 0
    for side, side_value in pairs(value) do
        if type(side) ~= "string" or not CSS_GAP_SIDES[side] then
            return nil, "Hyprland config field '" .. path .. "' contains an unknown gap side"
        end
        if type(side_value) ~= "number" or side_value ~= side_value
            or side_value == math.huge or side_value == -math.huge then
            return nil, "Hyprland config field '" .. path .. "' has an invalid " .. side .. " gap"
        end
        result[side] = side_value
        count = count + 1
    end
    if count == 0 then
        return nil, "Hyprland config field '" .. path .. "' contains no gap sides"
    end
    return result
end

local function set_nested_path(root, path, value)
    local cursor = root
    local start_at = 1
    while true do
        local dot = path:find(".", start_at, true)
        if not dot then
            cursor[path:sub(start_at)] = deep_copy(value)
            return
        end
        local key = path:sub(start_at, dot - 1)
        local child = cursor[key]
        if type(child) ~= "table" then
            child = {}
            cursor[key] = child
        end
        cursor = child
        start_at = dot + 1
    end
end

-- Power Saver snapshots only the exact leaves that its overlay changes.
-- Capturing the entire appearance schema was fragile: unrelated values such
-- as decoration.glow.color, blur variants and font weights can be exposed by
-- hl.get_config() using a representation that differs from the Lua config
-- input type. Those values are not changed by Power Saver and must not be
-- read, serialized, or written back during unlock.
local function capture_overlay_state(overlay_template)
    local previous_values = {}
    local supported_overlay = {}
    local captured_count = 0
    local first_read_error = nil

    local function visit(node, prefix)
        for key, requested_value in pairs(node) do
            local path = prefix == "" and tostring(key) or (prefix .. "." .. tostring(key))
            if type(requested_value) == "table" then
                visit(requested_value, path)
            else
                local read_ok, current_value = pcall(hl.get_config, path)
                if not read_ok then
                    first_read_error = first_read_error or (path .. ": " .. tostring(current_value))
                elseif current_value ~= nil then
                    local normalized = current_value
                    local compatible = type(current_value) == type(requested_value)

                    -- Hyprland 0.57 represents css_gaps as a per-side table,
                    -- although hl.config accepts a single integer as an update.
                    if is_css_gap_path(path) and type(current_value) == "table" then
                        normalized = validate_css_gaps(current_value, path)
                        compatible = normalized ~= nil
                    elseif type(current_value) == "number" then
                        compatible = compatible and current_value == current_value
                            and current_value ~= math.huge and current_value ~= -math.huge
                    end

                    if compatible then
                        set_nested_path(previous_values, path, normalized)
                        set_nested_path(supported_overlay, path, requested_value)
                        captured_count = captured_count + 1
                    else
                        first_read_error = first_read_error or (path .. ": unsupported live value type "
                            .. type(current_value) .. " (overlay expects " .. type(requested_value) .. ")")
                    end
                end
                -- nil means the option is unavailable/unset in this build.
                -- Leave it out of both the overlay and restore patch so we do
                -- not invent a default and later overwrite the user's config.
            end
        end
    end

    visit(overlay_template, "")
    if captured_count == 0 then
        return nil, nil, "Could not capture any supported Power Saver appearance options"
            .. (first_read_error and (": " .. first_read_error) or "")
    end

    return previous_values, supported_overlay, captured_count
end

local function capture_pre_lock_state()
    local appearance_snapshot, appearance_overlay, captured_count_or_error =
        capture_overlay_state(LOW_POWER_APPEARANCE)
    if not appearance_snapshot then
        return nil, appearance_overlay or captured_count_or_error
    end

    -- animations.lua intentionally returns nil when a failed apply and failed
    -- rollback leave the live compositor tree unknown. Falling back to the
    -- selected profile cursor here would invent a state that may not be live.
    local animation_snapshot = animation_profiles.get_current_snapshot_data()
    if type(animation_snapshot) ~= "table" then
        return nil, "Could not capture the active animation profile; its live state is unknown"
    end

    local animation_direction = animation_profiles.get_workspace_direction()
    if animation_direction ~= "horizontal" and animation_direction ~= "vertical" then
        return nil, "Could not capture a valid active workspace direction"
    end

    return {
        appearance = appearance_snapshot,
        appearance_overlay = appearance_overlay,
        appearance_captured_count = captured_count_or_error,
        animation = deep_copy(animation_snapshot),
        animation_direction = animation_direction,
        appearance_profile = M.current_appearance_profile and M.current_appearance_profile(),
        animation_profile = M.current_animation_profile and M.current_animation_profile(),
        unified_profile = M.current_profile and M.current_profile(),
    }
end

local function notify(message, icon, timeout)
    notifications.show(message, icon or "info", timeout or 1800)
end

function M.is_appearance_locked()
    return appearance_locked
end

function M.notify_appearance_locked()
    if not appearance_locked then return false end
    local now = os.time()
    if now - last_locked_notice_at >= 2 then
        last_locked_notice_at = now
        notify("Appearance locked · Super+Ctrl+P to unlock", "warn", 1800)
    end
    return true
end

-- The unified cycle cursor is independent from both partial-switch cursors.
-- Win+N / Win+Shift+N advance this main cursor, regardless of any intervening
-- Win+Ctrl+N (animation-only) or Win+Alt+N (appearance-only) changes.
local current_profile_index = 1
local current_appearance_index = 1
local current_animation_index = 1

rebuild_profile_order()

-- Replace the saved-profile list without disk I/O. If the selected custom
-- profile disappears, move to the last built-in item immediately before the
-- custom section.
function M.set_custom_profiles(names)
    if type(names) ~= "table" then
        return false, "Custom profile names must be a table"
    end

    local previous_name = combined_profile_order[current_profile_index]
    local cleaned, seen = {}, {}
    for _, name in ipairs(names) do
        if is_custom_profile(name) then
            name = string.lower(name)
            if not seen[name] then
                cleaned[#cleaned + 1] = name
                seen[name] = true
            end
        end
    end
    table.sort(cleaned, custom_name_less)

    local changed = #cleaned ~= #custom_profile_names
    if not changed then
        for index, name in ipairs(cleaned) do
            if custom_profile_names[index] ~= name then
                changed = true
                break
            end
        end
    end
    if not changed then return false end

    custom_profile_names = cleaned
    rebuild_profile_order()

    local next_index = previous_name and combined_indexes[previous_name] or nil
    if not next_index and is_custom_profile(previous_name) then
        next_index = #builtin_profile_order > 0 and #builtin_profile_order or 1
    end
    current_profile_index = next_index or 1
    return true
end

local function profile_index(name)
    return combined_indexes[name]
end

local function builtin_profile_index(name)
    return builtin_indexes[name]
end

local function apply_one(module, name, label)
    local call_ok, result_ok, result = pcall(module.apply, name)
    if not call_ok then
        notify(label .. " error: " .. tostring(result_ok), "err", 3500)
        return false
    end
    if not result_ok then
        notify(label .. " error: " .. tostring(result), "err", 3500)
        return false
    end
    return true, result
end

local function restore_appearance(name, context)
    local call_ok, restored, detail = pcall(appearance_profiles.apply, name)
    if call_ok and restored == true then
        return true
    end

    local reason = call_ok and detail or restored
    notify(
        "Appearance rollback failed after " .. context .. ": " .. tostring(reason)
            .. " · live settings may be partially changed",
        "err",
        5000
    )
    return false, reason
end

local function apply_profile(index, mode, show_notification)
    if appearance_locked then
        M.notify_appearance_locked()
        return false
    end

    local order = mode == "all" and get_profile_order() or get_builtin_profile_order()
    local name = order[index]
    if not name then
        return false
    end

    -- Load the saved snapshot module only when a custom_N entry is selected.
    -- This avoids a module-load cycle and keeps ordinary profile cycling cheap.
    if mode == "all" and is_custom_profile(name) then
        local loaded, custom_profiles = pcall(require, "hypr_dots.custom_profiles")
        if not loaded then
            notify("Custom profile error: " .. tostring(custom_profiles), "err", 3500)
            return false
        end

        local call_ok, applied = pcall(custom_profiles.apply, name)
        if not call_ok then
            notify("Custom profile error: " .. tostring(applied), "err", 3500)
            return false
        end
        if not applied then
            return false
        end

        current_profile_index = index
        return true
    end

    local builtin_index = builtin_profile_index(name)
    if not builtin_index then
        return false
    end

    local needs_appearance = mode == "appearance" or mode == "all"
    local needs_animation = mode == "animation" or mode == "all"
    local previous_appearance = get_builtin_profile_order()[current_appearance_index]

    if needs_appearance then
        local ok = apply_one(appearance_profiles, name, "Appearance")
        if not ok then
            -- hl.config can fail after partially applying a tree. Restore the
            -- last known appearance preset and keep all cursors unchanged.
            if previous_appearance then
                restore_appearance(previous_appearance, "appearance apply failure")
            end
            return false
        end
    end

    if needs_animation then
        local ok = apply_one(animation_profiles, name, "Animation")
        if not ok then
            -- animations.lua performs its own best-effort leaf rollback. If
            -- this was a complete profile switch, restore the appearance half.
            if needs_appearance and previous_appearance then
                restore_appearance(previous_appearance, "animation apply failure")
            end
            return false
        end
    end

    -- Update navigation state only after every requested component succeeds.
    if needs_appearance then
        current_appearance_index = builtin_index
    end
    if needs_animation then
        current_animation_index = builtin_index
    end
    if mode == "all" then
        current_profile_index = index
    end

    if show_notification then
        local label = mode == "animation" and "Animation"
            or (mode == "appearance" and "Appearance" or "Profile")
        notify(label .. ": " .. name, "info", 1800)
    end
    return true
end

local function cycle_profile(direction, mode)
    if appearance_locked then
        M.notify_appearance_locked()
        return
    end

    -- Custom snapshots can be added or deleted outside Hyprland while the
    -- compositor is running. Refresh the disk-backed list before computing
    -- the next unified profile, avoiding stale entries and stale cursors.
    if mode == "all" then
        local loaded, custom_profiles = pcall(require, "hypr_dots.custom_profiles")
        if not loaded then
            notify("Could not refresh Custom profiles: " .. tostring(custom_profiles), "err", 3500)
            return
        end
        if type(custom_profiles.refresh) ~= "function" then
            notify("Custom profile refresh is unavailable", "err", 3500)
            return
        end
        local call_ok, refreshed, refresh_error = pcall(custom_profiles.refresh, true)
        if not call_ok or refreshed ~= true then
            local detail = call_ok and refresh_error or refreshed
            notify("Could not refresh Custom profiles: " .. tostring(detail), "err", 3500)
            return
        end
    end

    -- Only the unified cycle contains the virtual Custom entry. Partial
    -- animation/appearance cycles continue to use built-in profiles only.
    local order = mode == "all" and get_profile_order() or get_builtin_profile_order()
    local current_index

    if mode == "all" then
        -- Unified forward/backward cycling always follows the main cursor,
        -- never whichever partial profile was most recently changed.
        current_index = current_profile_index
    elseif mode == "appearance" then
        current_index = current_appearance_index
    else
        current_index = current_animation_index
    end

    if #order == 0 then
        return
    end
    if type(current_index) ~= "number" or current_index < 1 or current_index > #order then
        current_index = 1
    end

    local next_index = ((current_index - 1 + direction) % #order) + 1
    apply_profile(next_index, mode, true)
end

-- Super+N: apply the complete profile (appearance + animation).
bind_appearance(vars.mainMod .. " + N", function()
    cycle_profile(1, "all")
end)

bind_appearance(vars.mainMod .. " + SHIFT + N", function()
    cycle_profile(-1, "all")
end)

-- Super+Ctrl+N: advance only the animation part of the selected profile.
bind_appearance(vars.mainMod .. " + CTRL + N", function()
    cycle_profile(1, "animation")
end)

-- Super+Alt+N: advance only appearance/effects, leaving animations untouched.
bind_appearance(vars.mainMod .. " + ALT + N", function()
    cycle_profile(1, "appearance")
end)

-- MainMod+Ctrl+P toggles the Power Saver appearance lock. The lock is only
-- available while the actual system power profile is Power Saver.
bind_appearance(vars.mainMod .. " + CTRL + P", function()
    M.toggle_appearance_lock()
end)

local power_cycle_pending = false
local power_cycle_timer = nil
local power_query_pending = false
local power_query_waiters = {}
local unloaded = false

-- Noctalia changes the system profile asynchronously. Four 220 ms probes were
-- too short on slower sessions: the cycle command could succeed, but the
-- appearance lock would never be synchronized after the early timeout.
local POWER_CYCLE_PROBE_INTERVAL_MS = 250
local POWER_CYCLE_MAX_ATTEMPTS = 20

local function normalize_power_profile(value)
    if type(value) ~= "string" then return nil end
    value = string.lower(value:match("^%s*(.-)%s*$") or "")
    if value == "battery-saver" then value = "power-saver" end
    if value == "power-saver" or value == "balanced" or value == "performance" then
        return value
    end
    return nil
end

local function read_power_profile_async(callback)
    if type(callback) ~= "function" then
        return false, "power profile query callback is required"
    end
    if unloaded then return false, "profile switcher is unloading" end

    if power_query_pending then
        power_query_waiters[#power_query_waiters + 1] = callback
        return true
    end

    power_query_pending = true
    power_query_waiters = { callback }

    local started, handle_or_error = async_command.run(
        "timeout 1s powerprofilesctl get",
        function(result)
            if unloaded then return end
            power_query_pending = false

            local profile = result.ok and normalize_power_profile(result.output) or nil
            local waiters = power_query_waiters
            power_query_waiters = {}

            local detail
            if not profile then
                detail = result.error or "could not read active power profile"
            end
            for _, waiter in ipairs(waiters) do
                local ok, err = pcall(waiter, profile, detail)
                if not ok and type(hl.print) == "function" then
                    pcall(hl.print, "[HyprDots] power profile callback failed:", tostring(err))
                end
            end
        end,
        { interval_ms = 100, timeout_ms = 1600, max_output_bytes = 128 }
    )

    if not started then
        -- Do not invoke queued callbacks synchronously on dispatch failure.
        -- Callers handle the returned error once, avoiding duplicate retries.
        power_query_pending = false
        power_query_waiters = {}
        return false, handle_or_error
    end

    return true, handle_or_error
end

local function stop_power_cycle_timer()
    if power_cycle_timer then
        pcall(function() power_cycle_timer:set_enabled(false) end)
        power_cycle_timer = nil
    end
    power_cycle_pending = false
end

-- Power Saver applies an immutable low-resource overlay. Balanced and
-- Performance never lock the user out and do not force a theme/prefix change.
local function apply_low_power_overlay(overlay_config)
    -- Retries and rollback paths reuse the exact supported option patch that
    -- was captured before the lock. Never rebuild it from the full schema.
    if type(overlay_config) ~= "table" then
        overlay_config = power_saver_restore_snapshot
            and power_saver_restore_snapshot.appearance_overlay or nil
    end
    if type(overlay_config) ~= "table" then
        return false, "No supported Power Saver appearance patch is available"
    end

    local config_ok, config_result = pcall(hl.config, deep_copy(overlay_config))
    if not config_ok or config_result == false then
        local detail = config_ok and "Hyprland rejected low-power appearance" or config_result
        return false, "Could not apply low-power appearance: " .. tostring(detail)
    end

    local animation_ok, animation_result, animation_error = pcall(
        animation_profiles.apply_snapshot,
        LOW_POWER_ANIMATION_SNAPSHOT,
        "vertical",
        "power_saver_lock"
    )
    if not animation_ok then
        return false, "Could not disable animations: " .. tostring(animation_result)
    end
    if not animation_result then
        return false, "Could not disable animations: " .. tostring(animation_error)
    end
    return true
end

local function restore_pre_lock_state(snapshot)
    if type(snapshot) ~= "table" then
        return false, "No pre-lock appearance snapshot is available"
    end

    local appearance_ok, appearance_result = pcall(hl.config, deep_copy(snapshot.appearance or {}))
    local appearance_restored = appearance_ok and appearance_result ~= false
    local appearance_error = appearance_ok and "Hyprland rejected restored appearance" or appearance_result
    local animation_ok, animation_result, animation_error = pcall(
        animation_profiles.apply_snapshot,
        snapshot.animation,
        snapshot.animation_direction or "vertical",
        snapshot.animation and snapshot.animation.source or "power_restore"
    )

    local animation_restored = animation_ok and animation_result == true
    if not appearance_restored or not animation_restored then
        local details = {}
        if not appearance_restored then
            details[#details + 1] = "appearance: " .. tostring(appearance_error)
        end
        if not animation_restored then
            details[#details + 1] = "animation: " .. tostring(animation_ok and animation_error or animation_result)
        end
        return false, table.concat(details, "; ")
    end
    return true
end

local function enter_appearance_lock()
    if appearance_locked then
        -- A prior partial transition may have retained the guard and snapshot
        -- while the overlay itself failed. Retry only when the overlay is known
        -- to be incomplete; do not reapply it on every normal power poll.
        if appearance_overlay_applied then return true end
        local reapplied, reapply_error = apply_low_power_overlay()
        if not reapplied then
            return false, "Could not re-apply Power Saver appearance: " .. tostring(reapply_error)
        end
        appearance_overlay_applied = true
        return true
    end

    local snapshot, snapshot_error = capture_pre_lock_state()
    if not snapshot then
        notify("Could not lock appearance: " .. tostring(snapshot_error), "err", 4000)
        return false, snapshot_error
    end

    local applied, apply_error = apply_low_power_overlay(snapshot.appearance_overlay)
    if not applied then
        -- Best-effort rollback keeps the desktop usable if any part of the
        -- low-power overlay is rejected by the running Hyprland version.
        local restored, restore_error = restore_pre_lock_state(snapshot)
        if restored then
            appearance_overlay_applied = false
            notify(tostring(apply_error), "err", 4000)
            return false, apply_error
        end

        -- Both the overlay and rollback failed. Keep the original snapshot
        -- and guard the partially changed desktop; a later power-profile sync
        -- will retry the overlay rather than silently exposing partial state.
        power_saver_restore_snapshot = snapshot
        appearance_locked = true
        appearance_overlay_applied = false
        local reapplied, reapply_error = apply_low_power_overlay()
        local detail = tostring(apply_error) .. "; rollback failed: " .. tostring(restore_error)
        if reapplied then
            appearance_overlay_applied = true
            notify("Power Saver lock engaged after a failed rollback; original settings are saved",
                "warn", 4500)
            return true
        end

        detail = detail .. "; overlay retry failed: " .. tostring(reapply_error)
        notify("Power Saver transition is incomplete; appearance remains guarded: " .. detail,
            "err", 5000)
        return false, detail
    end

    power_saver_restore_snapshot = snapshot
    appearance_locked = true
    appearance_overlay_applied = true
    notify("Appearance locked", "warn", 2400)
    return true
end

local function leave_appearance_lock(restore_previous)
    if not appearance_locked then return true end

    local restored = true
    local restore_error
    if restore_previous then
        if type(power_saver_restore_snapshot) ~= "table" then
            return false, "No pre-lock appearance snapshot is available"
        end
        restored, restore_error = restore_pre_lock_state(power_saver_restore_snapshot)
    end

    if not restored then
        -- Restoring appearance and animation is a two-part operation. If one
        -- half fails, do not discard the snapshot or mark the lock as cleared:
        -- that would leave a partially restored desktop with no retry path.
        -- Reapply the low-power overlay and keep the original snapshot so the
        -- next power-profile synchronization can retry the restore.
        local overlay_restored, overlay_error = apply_low_power_overlay()
        appearance_locked = true
        appearance_overlay_applied = overlay_restored == true
        if not overlay_restored then
            restore_error = tostring(restore_error)
                .. "; low-power overlay rollback also failed: " .. tostring(overlay_error)
        else
            restore_error = tostring(restore_error)
                .. "; Power Saver lock remains active and restoration can be retried"
        end
        return false, restore_error
    end

    appearance_locked = false
    appearance_overlay_applied = false
    power_saver_restore_snapshot = nil
    return true
end

function M.handle_power_profile(power_profile)
    if type(power_profile) ~= "string" then
        notify("Invalid power profile result", "warn", 3000)
        return false, "Invalid power profile result"
    end

    power_profile = string.lower(power_profile)
    if power_profile == "battery-saver" then power_profile = "power-saver" end

    if power_profile == "power-saver" then
        -- A duplicate sync while still in Power Saver must not re-lock after
        -- the user explicitly unlocked with Super+Ctrl+P.
        if active_power_profile ~= "power-saver"
            or (appearance_locked and not appearance_overlay_applied) then
            local ok, err = enter_appearance_lock()
            if not ok then return false, err end
        end
        active_power_profile = "power-saver"
        return true, power_profile, appearance_locked and "locked" or "unlocked"
    end

    if power_profile == "balanced" or power_profile == "performance" then
        local was_locked = appearance_locked
        if was_locked then
            local ok, err = leave_appearance_lock(true)
            if not ok then
                active_power_profile = power_profile
                notify("Could not restore the previous appearance; Power Saver lock remains active: "
                    .. tostring(err), "warn", 4500)
                return false, err
            end
            notify("Appearance unlocked", "info", 2200)
        end
        active_power_profile = power_profile
        return true, power_profile, "unlocked"
    end

    local message
    if power_profile == "cycle-error" then
        message = "Could not cycle the Noctalia power profile"
    elseif power_profile == "unknown" then
        message = "Could not read the active power profile (powerprofilesctl get)"
    else
        message = "Unsupported power profile: " .. power_profile
    end
    notify(message, "warn", 3500)
    return false, message
end

function M.unlock_appearance()
    if not appearance_locked then
        if active_power_profile == "power-saver" then
            notify("Appearance already unlocked", "info", 1600)
        else
            notify("Appearance lock is only active in Power Saver", "info", 2000)
        end
        return false
    end

    local first_profile = builtin_profile_order[1]
    local first_index = first_profile and builtin_indexes[first_profile] or nil
    if not first_index then
        notify("Could not unlock: no built-in profile is available", "err", 3500)
        return false
    end

    -- Manual unlock intentionally starts from the first built-in profile,
    -- rather than restoring the profile that was active before Power Saver.
    appearance_locked = false
    appearance_overlay_applied = false
    local applied = apply_profile(first_index, "all", false)
    if not applied then
        appearance_locked = true
        local reapplied, lock_error = apply_low_power_overlay()
        appearance_overlay_applied = reapplied == true
        if not reapplied then
            -- Keep the guard and saved pre-lock snapshot even if the visual
            -- overlay could not be fully re-applied. Clearing the lock here
            -- would expose a partially modified appearance to profile and
            -- appearance shortcuts; switching out of Power Saver can retry
            -- restoration from the preserved snapshot.
            appearance_locked = true
            notify("Unlock failed; appearance remains guarded, but the low-power overlay "
                .. "could not be fully restored: " .. tostring(lock_error), "err", 4500)
        else
            notify("Could not unlock appearance; Power Saver lock remains active", "err", 3500)
        end
        return false
    end

    power_saver_restore_snapshot = nil
    appearance_overlay_applied = false
    notify("Appearance unlocked", "info", 2400)
    return true
end

function M.toggle_appearance_lock()
    if appearance_locked then
        return M.unlock_appearance()
    end

    -- The manual lock shortcut can be pressed immediately after Super+P.
    -- Do not trust only the cached profile name: the compositor may receive
    -- this key before the asynchronous profile-cycle confirmation has landed.
    if active_power_profile == "power-saver" then
        return enter_appearance_lock()
    end

    local started, query_error = read_power_profile_async(function(profile, detail)
        if not profile then
            notify("Could not verify the active power profile: "
                .. tostring(detail or "unknown error"), "warn", 3500)
            return
        end

        if profile == "power-saver" then
            local locked, lock_error = M.handle_power_profile(profile)
            if not locked then
                notify("Could not lock appearance: " .. tostring(lock_error), "err", 4000)
            end
            return
        end

        -- Keep the cached profile synchronized even when the requested lock
        -- is unavailable in the currently active mode.
        M.handle_power_profile(profile)
        notify("Appearance lock is only available in Power Saver", "info", 2200)
    end)

    if not started then
        notify("Could not check the active power profile: " .. tostring(query_error), "err", 3500)
        return false
    end
    return true
end

function M.sync_power_profile(callback, options)
    options = type(options) == "table" and options or {}
    local apply_profile = options.apply_profile ~= false
    local started, start_error = read_power_profile_async(function(profile, query_error)
        if profile then
            -- Some callers need to validate that their request is still current
            -- before changing appearance state. They can query first and apply
            -- through handle_power_profile() only after their own lifecycle guard.
            local handled, actual_profile, detail
            if apply_profile then
                handled, actual_profile, detail = M.handle_power_profile(profile)
            else
                handled, actual_profile = true, profile
            end
            if type(callback) == "function" then
                pcall(callback, handled == true, actual_profile, detail)
            end
            return
        end

        local detail = query_error or "unknown power profile"
        if type(callback) == "function" then
            -- The callback owner handles retries and user feedback. Avoid a
            -- duplicate notification from this lower-level synchronization layer.
            pcall(callback, false, nil, detail)
        else
            M.handle_power_profile("unknown")
        end
    end)

    if not started and type(callback) ~= "function" then
        M.handle_power_profile("unknown")
    end
    return started, start_error
end

local function schedule_power_cycle_probe(before, attempts, last_apply_error)
    if not power_cycle_pending or unloaded then return end

    local timer_ok, timer_handle = pcall(hl.timer, function()
        power_cycle_timer = nil
        if unloaded or not power_cycle_pending then return end

        local next_attempt = attempts + 1
        local query_started, query_error = read_power_profile_async(function(current, read_error)
            if unloaded or not power_cycle_pending then return end

            local changed = current ~= nil and current ~= before
            if changed then
                -- A profile change is not enough by itself: applying the
                -- low-power overlay can transiently fail (for example while
                -- Hyprland is reloading config). Keep probing and retry the
                -- state transition instead of abandoning the lock after one
                -- failed apply.
                local handled, _, apply_error = M.handle_power_profile(current)
                if handled then
                    stop_power_cycle_timer()
                    return
                end
                last_apply_error = apply_error or "profile synchronization failed"
            elseif not current then
                last_apply_error = read_error or last_apply_error
            end

            if next_attempt >= POWER_CYCLE_MAX_ATTEMPTS then
                if current and not changed then
                    -- Synchronize the final observed state even if Noctalia
                    -- reported success but did not actually change profiles.
                    local handled, _, apply_error = M.handle_power_profile(current)
                    if not handled then
                        last_apply_error = apply_error or last_apply_error
                    end
                end

                stop_power_cycle_timer()
                if changed then
                    notify("Power profile changed to " .. tostring(current)
                        .. ", but appearance synchronization failed: "
                        .. tostring(last_apply_error or "unknown error"), "err", 4500)
                elseif current then
                    notify("Power profile did not change (still " .. current .. ")", "warn", 3000)
                else
                    notify("Power profile check failed: "
                        .. tostring(last_apply_error or read_error or "unknown error"), "warn", 3500)
                end
                return
            end

            schedule_power_cycle_probe(before, next_attempt, last_apply_error)
        end)

        if not query_started then
            if next_attempt >= POWER_CYCLE_MAX_ATTEMPTS then
                stop_power_cycle_timer()
                notify("Power profile check failed: " .. tostring(query_error), "warn", 3500)
            else
                schedule_power_cycle_probe(before, next_attempt, query_error or last_apply_error)
            end
        end
    end, { timeout = POWER_CYCLE_PROBE_INTERVAL_MS, type = "oneshot" })

    if not timer_ok or not timer_handle then
        stop_power_cycle_timer()
        local reason = timer_ok and "timer creation returned no handle" or tostring(timer_handle)
        notify("Could not confirm power profile change: " .. reason, "err", 3500)
        return
    end

    power_cycle_timer = timer_handle
end

function M.cycle_power_profile()
    if power_cycle_pending then
        notify("Power profile is still changing; please wait", "info", 1400)
        return false
    end
    if type(hl.exec_cmd) ~= "function" or type(hl.timer) ~= "function" then
        notify("Hyprland command/timer APIs are unavailable; could not cycle power profile", "err", 3500)
        return false
    end

    power_cycle_pending = true
    local query_started, query_error = read_power_profile_async(function(before, read_error)
        if unloaded or not power_cycle_pending then return end
        if not before then
            stop_power_cycle_timer()
            notify("Could not read the current power profile: " .. tostring(read_error or "unknown"), "err", 3500)
            return
        end

        local command_ok, command_result = pcall(hl.exec_cmd, vars.power_profile)
        if not command_ok or command_result == false then
            stop_power_cycle_timer()
            local detail = command_ok and "Hyprland refused to dispatch the command" or command_result
            notify("Power profile command error: " .. tostring(detail), "err", 3500)
            return
        end

        schedule_power_cycle_probe(before, 0)
    end)

    if not query_started then
        stop_power_cycle_timer()
        notify("Could not query power profile: " .. tostring(query_error), "err", 3500)
        return false
    end
    return true
end

-- Prefer Normal for startup, but keep the theme system usable when the user
-- intentionally removes that theme file. In that case the first discovered
-- theme becomes the initial profile.
local initial_order = get_builtin_profile_order()
local initial_index = profile_index("normal") or (#initial_order > 0 and 1 or nil)
if not initial_index or not apply_profile(initial_index, "all", false) then
    notify("Could not initialize an appearance profile", "warn", 3500)
else
    -- Respect a power-saver profile that was already active at login. The
    -- query is asynchronous and returns through handle_power_profile().
    M.sync_power_profile()
end

function M.current_profile()
    -- The main/global cursor is controlled by full profile changes only.
    local order = get_profile_order()
    return order[current_profile_index] or order[1]
end

function M.current_appearance_profile()
    return get_builtin_profile_order()[current_appearance_index]
end

function M.current_animation_profile()
    return get_builtin_profile_order()[current_animation_index]
end

function M.names()
    local order = get_profile_order()
    local copy = {}
    for index, name in ipairs(order) do
        copy[index] = name
    end
    return copy
end

-- A custom snapshot can combine a manually adjusted appearance with an
-- animation profile different from the unified profile. Restore all three
-- cursors independently so the existing profile-cycle shortcuts continue
-- from the exact state that was saved.
function M.sync_custom_profiles(unified_name, appearance_name, animation_name)
    if type(unified_name) ~= "string"
        or type(appearance_name) ~= "string"
        or type(animation_name) ~= "string" then
        return false, "Profile names must be strings"
    end

    unified_name = string.lower(unified_name)
    appearance_name = string.lower(appearance_name)
    animation_name = string.lower(animation_name)

    -- The unified cursor may point to the virtual Custom preset, while the
    -- appearance and animation cursors must always point to real profiles.
    local unified_index = profile_index(unified_name)
    local appearance_index = builtin_profile_index(appearance_name)
    local animation_index = builtin_profile_index(animation_name)

    if not unified_index or not appearance_index or not animation_index then
        return false, "One or more saved profiles are not registered"
    end

    local appearance_exists = false
    for _, name in ipairs(appearance_profiles.names()) do
        if string.lower(name) == appearance_name then
            appearance_exists = true
            break
        end
    end

    if not appearance_exists then
        return false, "Saved appearance profile is not registered: " .. appearance_name
    end

    if not animation_profiles.has(animation_name) then
        return false, "Saved animation profile is not registered: " .. animation_name
    end

    current_profile_index = unified_index
    current_appearance_index = appearance_index
    current_animation_index = animation_index
    return true
end


if type(hl.on) == "function" then
    hl.on("config.unload", function()
        unloaded = true
        stop_power_cycle_timer()
        power_query_pending = false
        power_query_waiters = {}
    end)
end

return M
