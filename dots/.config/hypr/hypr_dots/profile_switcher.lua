-- ============================================================
-- SAKURA PROFILE SWITCHER
-- Keeps profile cycling and power-profile synchronization separate
-- from the system shortcut definitions and animation data itself.
-- ============================================================

local vars = require("hypr_dots.variables")
local appearance_profiles = require("hypr_dots.appearance")
local animation_profiles = require("hypr_dots.animations")

if type(appearance_profiles) ~= "table" or type(appearance_profiles.apply) ~= "function" then
    error("hypr_dots.appearance must return a module table with apply(name)")
end
if type(animation_profiles) ~= "table" or type(animation_profiles.apply) ~= "function" then
    error("hypr_dots.animations must return a module table with apply(name)")
end

-- The animation module owns the built-in profile order. Keep reading it
-- dynamically so profiles registered later are still available.
local function get_builtin_profile_order()
    local order = animation_profiles.names()
    if type(order) ~= "table" or #order == 0 then
        error("hypr_dots.animations.names() must return the profile order")
    end
    return order
end

-- Custom is a virtual unified preset, not a built-in animation profile.
-- It appears in Win+N only while a valid snapshot exists on disk. Keep this
-- cached in memory so normal profile cycling does not perform file I/O.
local custom_available = false

local function get_profile_order()
    local builtin_order = get_builtin_profile_order()
    local order = {}

    -- Work on a copy: never mutate the animation module's canonical order.
    for index, name in ipairs(builtin_order) do
        order[index] = name
    end

    if custom_available then
        local performance_index
        for index, name in ipairs(order) do
            if string.lower(name) == "performance" then
                performance_index = index
                break
            end
        end

        -- Custom follows Performance; if no Performance profile exists, append.
        table.insert(order, performance_index and (performance_index + 1) or (#order + 1), "custom")
    end

    return order
end

local M = {}
-- The unified cycle cursor is independent from both partial-switch cursors.
-- Win+N / Win+Shift+N advance this main cursor, regardless of any intervening
-- Win+Ctrl+N (animation-only) or Win+Alt+N (appearance-only) changes.
-- A complete profile application (including Power Profile synchronization)
-- moves all three cursors; a partial application moves only its own cursor.
local current_profile_index = 1
local current_appearance_index = 1
local current_animation_index = 1

-- Toggle the virtual Custom entry after the snapshot module has checked the
-- file. Preserve the selected built-in profile when the list is rebuilt.
function M.set_custom_available(available)
    available = available == true
    if custom_available == available then
        return false
    end

    local previous_order = get_profile_order()
    local previous_name = previous_order[current_profile_index]

    custom_available = available
    local next_order = get_profile_order()
    local target_name = previous_name

    -- If the selected Custom entry is removed, anchor the cursor to
    -- Performance (the item immediately before Custom in the enabled list).
    if not available and target_name == "custom" then
        target_name = "performance"
    end

    local next_index
    for index, name in ipairs(next_order) do
        if name == target_name then
            next_index = index
            break
        end
    end

    current_profile_index = next_index or 1
    return true
end

function M.is_custom_available()
    return custom_available
end

local function notify(message, icon, timeout)
    hl.notification.create({
        text = message,
        timeout = timeout or 1800,
        icon = icon or "info",
        font_size = 16,
    })
end

local function profile_index(name)
    for index, profile_name in ipairs(get_profile_order()) do
        if profile_name == name then
            return index
        end
    end
    return nil
end

local function builtin_profile_index(name)
    for index, profile_name in ipairs(get_builtin_profile_order()) do
        if profile_name == name then
            return index
        end
    end
    return nil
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

local function apply_profile(index, mode, show_notification)
    local order = mode == "all" and get_profile_order() or get_builtin_profile_order()
    local name = order[index]
    if not name then
        return false
    end

    -- Custom is a virtual unified preset. Load its module only when selected;
    -- this avoids a module-load cycle because custom_appearance itself uses
    -- this switcher to synchronize the stored profile cursors.
    if mode == "all" and name == "custom" then
        local loaded, custom_appearance = pcall(require, "hypr_dots.custom_appearance")
        if not loaded then
            notify("Custom preset error: " .. tostring(custom_appearance), "err", 3500)
            return false
        end

        local call_ok, applied = pcall(custom_appearance.apply)
        if not call_ok then
            notify("Custom preset error: " .. tostring(applied), "err", 3500)
            return false
        end
        if not applied then
            return false
        end

        -- Applying the snapshot synchronizes its stored underlying profiles.
        -- The unified cycle itself should remain on the virtual Custom entry.
        current_profile_index = index
        return true
    end

    local builtin_index = builtin_profile_index(name)
    if not builtin_index then
        return false
    end

    if mode == "appearance" or mode == "all" then
        local ok = apply_one(appearance_profiles, name, "Appearance")
        if not ok then
            return false
        end
        current_appearance_index = builtin_index
    end

    if mode == "animation" or mode == "all" then
        local ok = apply_one(animation_profiles, name, "Animation")
        if not ok then
            return false
        end
        current_animation_index = builtin_index
    end

    -- Only a complete preset application changes the main/global cursor.
    -- Partial switches intentionally leave it alone, so the next Win+N or
    -- Win+Shift+N continues from the last unified preset selected.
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
hl.bind(vars.mainMod .. " + N", function()
    cycle_profile(1, "all")
end)

hl.bind(vars.mainMod .. " + SHIFT + N", function()
    cycle_profile(-1, "all")
end)

-- Super+Ctrl+N: advance only the animation part of the selected profile.
hl.bind(vars.mainMod .. " + CTRL + N", function()
    cycle_profile(1, "animation")
end)

-- Super+Alt+N: advance only appearance/effects, leaving animations untouched.
hl.bind(vars.mainMod .. " + ALT + N", function()
    cycle_profile(1, "appearance")
end)

local function power_profile_query_script()
    return [[
profile="$(timeout 2s powerprofilesctl get 2>/dev/null || true)"
case "$profile" in
    power-saver|battery-saver) target="power-saver" ;;
    balanced) target="balanced" ;;
    performance) target="performance" ;;
    *) target="unknown" ;;
esac
 ]]
end

local function dispatch_power_profile_result()
    return [[
hyprctl eval "require('hypr_dots.profile_switcher').handle_power_profile('$target')"
]]
end

local function run_async(command)
    if type(hl.exec_cmd) ~= "function" then
        notify("hl.exec_cmd is unavailable; power profile was not synchronized", "err", 3500)
        return false, "hl.exec_cmd is unavailable"
    end

    local ok, result = pcall(hl.exec_cmd, command)
    if not ok then
        notify("Power profile command error: " .. tostring(result), "err", 3500)
        return false, tostring(result)
    end
    return true
end

-- Every system power mode maps to a complete desktop preset. Performance
-- mode intentionally uses the lightweight Normal preset; only power-saver
-- activates the dedicated Performance preset (including disabled animations).
local POWER_PROFILE_PRESETS = {
    ["power-saver"] = "performance",
    ["battery-saver"] = "performance",
    ["balanced"] = "normal",
    ["performance"] = "normal",
}

function M.handle_power_profile(power_profile)
    if type(power_profile) ~= "string" then
        notify("Invalid power profile result", "warn", 3000)
        return false, "Invalid power profile result"
    end

    power_profile = string.lower(power_profile)
    local preset_name = POWER_PROFILE_PRESETS[power_profile]
    if not preset_name then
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

    local target_index = profile_index(preset_name)
    if not target_index then
        local message = "Mapped preset is missing: " .. preset_name
        notify(message, "err", 3500)
        return false, message
    end

    if not apply_profile(target_index, "all", false) then
        return false, "Could not apply the " .. preset_name .. " preset"
    end

    -- Win+P is intentionally silent on success. Keep error notifications
    -- above, but do not show a toast for a successfully synchronized mode.
    return true, power_profile, preset_name
end

function M.sync_power_profile()
    return run_async(power_profile_query_script() .. dispatch_power_profile_result())
end

function M.cycle_power_profile()
    -- All shell work runs in a child process. The bind callback itself only
    -- starts it, so neither the power-profile query nor the short settle delay
    -- can block Hyprland's input/event loop.
    local command = "if ! " .. vars.power_profile .. "; then target='cycle-error'; "
        .. "else sleep 0.15; " .. power_profile_query_script() .. "fi\n"
        .. dispatch_power_profile_result()
    return run_async(command)
end

-- Start with the same Normal baseline as the original combined switcher.
local normal_index = profile_index("normal")
if not normal_index or not apply_profile(normal_index, "all", false) then
    notify("Could not initialize the Normal profile", "warn", 3500)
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

return M
