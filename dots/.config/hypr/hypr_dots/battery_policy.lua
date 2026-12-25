-- ============================================================
-- SMART BATTERY POLICY
-- Native Hyprland Lua timers + direct sysfs reads.
-- No standalone shell script, daemon process, PID file, or lock file.
-- ============================================================

local vars = require("hypr_dots.variables")
local notifications = require("hypr_dots.notifications")
local async_command = require("hypr_dots.async_command")

local M = {}

-- Opt in/out here. Autostart always calls M.start(); when this is false,
-- no battery timers are created.
M.enabled = true

local policy_config = type(vars.smart_power_policy) == "table" and vars.smart_power_policy or {}

local function bounded_integer(value, default, minimum, maximum)
    local number = tonumber(value)
    if not number or number ~= number or number == math.huge or number == -math.huge then
        number = default
    end
    number = math.floor(number)
    if number < minimum then return minimum end
    if number > maximum then return maximum end
    return number
end

-- Prevent accidental zero/very-short polling intervals and invalid timer values.
local INTERVAL_MS = bounded_integer(policy_config.interval_ms, 120000, 10000, 3600000)
local START_DELAY_MS = bounded_integer(policy_config.start_delay_ms, 5000, 1, 60000)

local SUPPLY_ROOT = os.getenv("HYPR_DOTS_POWER_SUPPLY_ROOT")
if type(SUPPLY_ROOT) ~= "string" or SUPPLY_ROOT == "" or SUPPLY_ROOT:sub(1, 1) ~= "/" then
    SUPPLY_ROOT = "/sys/class/power_supply"
else
    SUPPLY_ROOT = SUPPLY_ROOT:gsub("/+$", "")
    if SUPPLY_ROOT == "" then SUPPLY_ROOT = "/" end
end

local function valid_supply_name(name)
    return type(name) == "string" and name:match("^[%w_.:%-]+$") ~= nil
end

local function normalize_supply_names(configured, defaults)
    local source = type(configured) == "table" and configured or defaults
    local names, seen = {}, {}
    for _, name in ipairs(source) do
        if valid_supply_name(name) and not seen[name] then
            names[#names + 1] = name
            seen[name] = true
        end
    end
    return names
end

-- Common Linux power_supply names. Keep these in variables.lua so a machine
-- with unusual ACPI/USB-C names can add their names without changing this module.
local BATTERY_NAMES = normalize_supply_names(
    policy_config.battery_supplies,
    { "BAT0", "BAT1", "BATC", "BATT" }
)
local ADAPTER_NAMES = normalize_supply_names(policy_config.adapter_supplies, {
    "AC", "AC0", "AC1", "ACAD", "ACDC", "ADP", "ADP0", "ADP1",
    "ACPI0003:00", "Mains", "USB", "USB_C", "USB_PD", "USB_PD_DRP",
    "CROS_USBPD_CHARGER0",
    "ucsi-source-psy-USBC000:001", "ucsi-source-psy-USBC000:002",
    "ucsi-source-psy-USBC001:001", "ucsi-source-psy-USBC001:002",
})

local running = false
local startup_timer = nil
local polling_timer = nil
local last_power_policy_key = nil
local last_brightness_policy_key = nil
local last_sensor_warning = false
local last_apply_warnings = {}
local pending_power_application = nil
local pending_brightness_application = nil
local latest_policy = nil

local POWER_CONFIRM_INTERVAL_MS = 220
local POWER_CONFIRM_ATTEMPTS = 4

local function notify(message, icon, timeout)
    notifications.show(message, icon or "info", timeout or 3000)
end

local function trim(value)
    if type(value) ~= "string" then return nil end
    return value:match("^%s*(.-)%s*$")
end

local function finite_number(value)
    local number = tonumber(value)
    if not number or number ~= number or number == math.huge or number == -math.huge then
        return nil
    end
    return number
end

local function read_line(path)
    local file = io.open(path, "r")
    if not file then return nil end

    local read_ok, value = pcall(file.read, file, "*l")
    pcall(file.close, file)
    if not read_ok then return nil end
    return trim(value)
end

local function supply_path(name, attribute)
    if not valid_supply_name(name) then return nil end
    local root = SUPPLY_ROOT == "/" and "" or SUPPLY_ROOT
    return root .. "/" .. name .. "/" .. attribute
end

local function read_supply_attribute(name, attribute)
    local path = supply_path(name, attribute)
    if not path then return nil end
    return read_line(path)
end

local function read_power_state()
    local capacity_sum = 0
    local battery_count = 0
    local plugged = false
    local energy_now_sum, energy_full_sum = 0, 0
    local batteries_with_energy = 0

    for _, name in ipairs(BATTERY_NAMES) do
        -- Charging status is useful even if capacity is temporarily unreadable.
        if read_supply_attribute(name, "status") == "Charging" then
            plugged = true
        end

        local capacity = finite_number(read_supply_attribute(name, "capacity"))
        if capacity and capacity >= 0 and capacity <= 100 then
            capacity_sum = capacity_sum + capacity
            battery_count = battery_count + 1

            local energy_now = finite_number(read_supply_attribute(name, "energy_now"))
            local energy_full = finite_number(read_supply_attribute(name, "energy_full"))
            if energy_now and energy_full and energy_now >= 0 and energy_full > 0 then
                energy_now_sum = energy_now_sum + energy_now
                energy_full_sum = energy_full_sum + energy_full
                batteries_with_energy = batteries_with_energy + 1
            end
        end
    end

    for _, name in ipairs(ADAPTER_NAMES) do
        if read_supply_attribute(name, "online") == "1" then
            plugged = true
        end
    end

    if battery_count == 0 then
        -- A connected adapter is enough to select the AC policy. Capacity can
        -- temporarily be unreadable during resume or an ACPI/sysfs refresh.
        -- Do not let that transient battery read failure block the AC target.
        if plugged then
            return {
                percent = nil,
                plugged = true,
                battery_count = 0,
            }
        end
        return nil, "No readable battery capacity was found under " .. SUPPLY_ROOT
    end

    -- When every battery exposes energy values, weight percentages by each
    -- battery's full energy. Otherwise use the kernel-reported capacity mean.
    local percent
    if batteries_with_energy == battery_count and energy_full_sum > 0 then
        percent = math.floor((energy_now_sum / energy_full_sum * 100) + 0.5)
    else
        percent = math.floor((capacity_sum / battery_count) + 0.5)
    end
    percent = math.max(0, math.min(100, percent))

    return {
        percent = percent,
        plugged = plugged,
        battery_count = battery_count,
    }
end

local function policy_for(state)
    -- Use the effective target as the transition key. AC and a high battery
    -- level share Performance/75%, so plugging or unplugging while those
    -- targets are already active must not reapply them or override manual edits.
    if state.plugged or state.percent > 45 then
        return "performance:75", "performance", 75
    end
    if state.percent > 20 then
        return "balanced:50", "balanced", 50
    end
    return "power-saver:25", "power-saver", 25
end

local function disable_timer(timer)
    if timer then
        pcall(function() timer:set_enabled(false) end)
    end
end

local function cancel_request(request)
    if not request then return end
    disable_timer(request.confirmation_timer)
    request.confirmation_timer = nil
    if request.command_handle then
        async_command.cancel(request.command_handle)
        request.command_handle = nil
    end
end

local function notify_apply_error(kind, detail)
    local message = tostring(detail)
    if last_apply_warnings[kind] ~= message then
        last_apply_warnings[kind] = message
        notify("Smart power policy · " .. kind .. ": " .. message, "warn", 4500)
    end
end

local function clear_apply_error(kind)
    last_apply_warnings[kind] = nil
end

local function apply_latest_power_policy()
    if not running or not latest_policy then return end
    local current = latest_policy
    if last_power_policy_key == current.key then return end

    if pending_power_application then
        -- Do not start overlapping powerprofilesctl operations. The in-flight
        -- command is allowed to finish, then the newest bucket is applied.
        return
    end

    local loaded, profile_switcher = pcall(require, "hypr_dots.profile_switcher")
    if not loaded then
        notify_apply_error("power profile", "could not load profile switcher: " .. tostring(profile_switcher))
        return
    end
    if type(profile_switcher.sync_power_profile) ~= "function" then
        notify_apply_error("power profile", "profile_switcher.sync_power_profile is unavailable")
        return
    end

    local request = {
        policy_key = current.key,
        target = current.profile,
        attempts = 0,
        percent = current.percent,
        plugged = current.plugged,
        profile_switcher = profile_switcher,
    }
    -- A new transition invalidates the previous bucket marker immediately.
    -- If the battery moves A -> B -> A while B is still pending, A must be
    -- applied again after B completes instead of trusting the stale A marker.
    last_power_policy_key = nil
    pending_power_application = request

    local function finish_request(success, detail)
        if pending_power_application ~= request then return end
        pending_power_application = nil
        cancel_request(request)

        if success then
            clear_apply_error("power profile")
            clear_apply_error("power profile confirmation")
            -- Mark only if this is still the active bucket. If the battery
            -- crossed another threshold while the command was in flight, the
            -- newest target is applied immediately below.
            if latest_policy and latest_policy.key == request.policy_key then
                last_power_policy_key = request.policy_key
            end
        elseif request.command_succeeded then
            -- The setter itself succeeded. If reading the resulting profile
            -- fails or a later actor changes it before confirmation, do not
            -- issue the setter again every 120 seconds in the same bucket:
            -- that would override a user's manual power-profile choice.
            if latest_policy and latest_policy.key == request.policy_key then
                last_power_policy_key = request.policy_key
            end
            notify_apply_error("power profile confirmation", tostring(detail))
        else
            notify_apply_error("power profile", "could not apply " .. request.target .. ": " .. tostring(detail))
        end

        if running and latest_policy
            and latest_policy.key ~= request.policy_key
            and last_power_policy_key ~= latest_policy.key then
            apply_latest_power_policy()
        end
    end

    local function schedule_confirmation()
        if not running or pending_power_application ~= request then return end

        local timer_ok, timer_handle = pcall(hl.timer, function()
            request.confirmation_timer = nil
            if not running or pending_power_application ~= request then return end

            request.attempts = request.attempts + 1
            local started, start_error = request.profile_switcher.sync_power_profile(function(queried, actual, detail)
                -- Query completion can arrive after M.stop() or after a newer
                -- battery bucket supersedes this request. Do not let a stale
                -- confirmation mutate the appearance lock.
                if not running or pending_power_application ~= request then return end

                local handled, applied_profile, apply_detail = false, actual, detail

                -- A power-mode notification describes the actual system profile,
                -- not whether the appearance overlay succeeded. Notify once as
                -- soon as the requested system mode is confirmed, even if a
                -- separate appearance restore/lock operation needs a retry.
                if queried == true and actual == request.target
                    and request.previous_profile
                    and request.previous_profile ~= actual
                    and not request.mode_notification_sent
                    and latest_policy and latest_policy.key == request.policy_key then
                    request.mode_notification_sent = true
                    notifications.power_mode_changed(
                        actual,
                        request.percent,
                        request.plugged
                    )
                end

                if queried == true and type(actual) == "string"
                    and type(request.profile_switcher.handle_power_profile) == "function" then
                    local apply_ok, result, profile_result, result_detail = pcall(
                        request.profile_switcher.handle_power_profile,
                        actual
                    )
                    if apply_ok then
                        handled = result == true
                        applied_profile = profile_result or actual
                        apply_detail = result_detail
                    else
                        apply_detail = tostring(result)
                    end
                end

                if handled == true and applied_profile == request.target then
                    finish_request(true)
                    return
                end

                if request.attempts >= POWER_CONFIRM_ATTEMPTS then
                    local reason = apply_detail or applied_profile or "profile change could not be confirmed"
                    finish_request(false, reason)
                else
                    schedule_confirmation()
                end
            end, { apply_profile = false })

            if not started then
                if request.attempts >= POWER_CONFIRM_ATTEMPTS then
                    finish_request(false, start_error or "could not start profile query")
                else
                    schedule_confirmation()
                end
            end
        end, { timeout = POWER_CONFIRM_INTERVAL_MS, type = "oneshot" })

        if not timer_ok or not timer_handle then
            local reason = timer_ok and "timer creation returned no handle" or tostring(timer_handle)
            finish_request(false, reason)
            return
        end
        request.confirmation_timer = timer_handle
    end

    local function dispatch_power_profile_set()
        if not running or pending_power_application ~= request then return end

        -- If another battery bucket became active while the preflight query was
        -- running, skip the stale setter and immediately process the newest one.
        if latest_policy and latest_policy.key ~= request.policy_key then
            pending_power_application = nil
            cancel_request(request)
            apply_latest_power_policy()
            return
        end

        local started, command_handle_or_error = async_command.run(
            "timeout 2s powerprofilesctl set " .. request.target,
            function(result)
                if not running or pending_power_application ~= request then return end
                request.command_handle = nil
                if not result.ok then
                    finish_request(false, result.error or ("exit status " .. tostring(result.exit_code)))
                    return
                end
                request.command_succeeded = true
                schedule_confirmation()
            end,
            { interval_ms = 100, timeout_ms = 2600, max_output_bytes = 1024 }
        )

        if not started then
            finish_request(false, command_handle_or_error)
            return
        end
        request.command_handle = command_handle_or_error
    end

    -- Read the previous effective profile once so the user is notified only
    -- when the smart battery policy actually changes the system power mode.
    -- A failed preflight must not block setting the policy target.
    local query_call_ok, query_started, query_error = pcall(
        profile_switcher.sync_power_profile,
        function(queried, previous_profile)
            if not running or pending_power_application ~= request then return end
            if queried == true and type(previous_profile) == "string" then
                request.previous_profile = previous_profile
            end
            dispatch_power_profile_set()
        end,
        { apply_profile = false, purpose = "smart_power_preflight" }
    )

    if not query_call_ok then
        request.preflight_error = tostring(query_started)
        dispatch_power_profile_set()
    elseif query_started ~= true then
        request.preflight_error = tostring(query_error or "could not read previous power profile")
        dispatch_power_profile_set()
    end
end

local function apply_latest_brightness_policy()
    if not running or not latest_policy then return end
    local current = latest_policy
    if last_brightness_policy_key == current.key then return end
    if pending_brightness_application then return end

    local request = {
        policy_key = current.key,
        target = bounded_integer(current.brightness, 50, 1, 100),
    }
    last_brightness_policy_key = nil
    pending_brightness_application = request

    local started, command_handle_or_error = async_command.run(
        "timeout 2s brightnessctl --class=backlight set " .. tostring(request.target) .. "%",
        function(result)
            if not running or pending_brightness_application ~= request then return end
            request.command_handle = nil
            pending_brightness_application = nil

            if result.ok then
                clear_apply_error("brightness")
                if latest_policy and latest_policy.key == request.policy_key then
                    last_brightness_policy_key = request.policy_key
                elseif latest_policy then
                    -- A new bucket arrived while the previous brightness
                    -- command was still running. Apply only the latest target.
                    apply_latest_brightness_policy()
                end
            else
                notify_apply_error("brightness", result.error or ("exit status " .. tostring(result.exit_code)))
                if latest_policy and latest_policy.key ~= request.policy_key then
                    apply_latest_brightness_policy()
                end
                -- On failure in the same bucket, leave the marker unset. The
                -- next normal battery poll retries once without enforcing a
                -- user's manual adjustment after a successful application.
            end
        end,
        { interval_ms = 100, timeout_ms = 2600, max_output_bytes = 1024 }
    )

    if not started then
        pending_brightness_application = nil
        return false, command_handle_or_error
    end
    request.command_handle = command_handle_or_error
    return true
end

function M.check_once()
    if not running then return false, "Smart power management is stopped" end

    local state, state_error = read_power_state()
    if not state then
        if not last_sensor_warning then
            last_sensor_warning = true
            notify(state_error, "warn", 4500)
        end
        return false, state_error
    end
    last_sensor_warning = false

    local policy_key, target_profile, target_brightness = policy_for(state)
    latest_policy = {
        key = policy_key,
        profile = target_profile,
        brightness = target_brightness,
        percent = state.percent,
        plugged = state.plugged,
    }

    apply_latest_power_policy()
    local brightness_ok, brightness_error = apply_latest_brightness_policy()
    if brightness_ok == false then
        notify_apply_error("brightness", brightness_error)
        return false, brightness_error
    end

    return true, latest_policy
end

local function safe_check()
    local ok, result, detail = pcall(M.check_once)
    if not ok then
        notify("Smart power policy error: " .. tostring(result), "err", 4500)
        return false
    end
    return result, detail
end

function M.start()
    if M.enabled ~= true then
        M.stop()
        return true, "disabled"
    end
    if running then return true, "already running" end
    if type(hl.timer) ~= "function" then
        notify("Smart power management requires Hyprland hl.timer()", "err", 4500)
        return false, "hl.timer is unavailable"
    end

    running = true
    last_power_policy_key = nil
    last_brightness_policy_key = nil
    latest_policy = nil
    last_sensor_warning = false
    last_apply_warnings = {}

    local startup_ok, startup_handle = pcall(hl.timer, function()
        startup_timer = nil
        if running then safe_check() end
    end, { timeout = START_DELAY_MS, type = "oneshot" })

    if not startup_ok or not startup_handle then
        running = false
        local reason = startup_ok and "timer creation returned no handle" or tostring(startup_handle)
        notify("Could not start smart power management: " .. reason, "err", 4500)
        return false, reason
    end
    startup_timer = startup_handle

    local polling_ok, polling_handle = pcall(hl.timer, function()
        if running then safe_check() end
    end, { timeout = INTERVAL_MS, type = "repeat" })

    if not polling_ok or not polling_handle then
        running = false
        disable_timer(startup_timer)
        startup_timer = nil
        local reason = polling_ok and "timer creation returned no handle" or tostring(polling_handle)
        notify("Could not create smart power polling timer: " .. reason, "err", 4500)
        return false, reason
    end

    polling_timer = polling_handle
    return true
end

function M.stop()
    running = false
    disable_timer(startup_timer)
    disable_timer(polling_timer)
    startup_timer = nil
    polling_timer = nil

    cancel_request(pending_power_application)
    cancel_request(pending_brightness_application)
    pending_power_application = nil
    pending_brightness_application = nil
    latest_policy = nil

    -- Re-enabling is a fresh opt-in session and applies the current bucket once.
    last_power_policy_key = nil
    last_brightness_policy_key = nil
    last_sensor_warning = false
    last_apply_warnings = {}
    return true
end

function M.is_running()
    return running
end

function M.is_enabled()
    return M.enabled == true and running == true
end

-- Runtime control for the complete smart battery policy. Disabling stops
-- both battery timers and invalidates pending power-profile / brightness
-- callbacks. A bounded command already dispatched to the OS may finish, but its
-- late result is ignored and no follow-up policy action is scheduled.
-- The current profile and brightness are intentionally left unchanged.
function M.set_enabled(enabled)
    local target = enabled == true
    if target then
        M.enabled = true
        local started, detail = M.start()
        if not started then
            M.enabled = false
            return false, detail
        end
        return true, detail
    end

    M.enabled = false
    M.stop()
    return true
end

function M.toggle_enabled()
    -- If startup previously failed while M.enabled remained true, treat the
    -- policy as inactive and let the shortcut retry starting it.
    local currently_active = M.enabled == true and running == true
    local target = not currently_active
    local changed, detail = M.set_enabled(target)
    if not changed then
        notify("Smart battery management could not be " .. (target and "enabled" or "disabled")
            .. ": " .. tostring(detail), "err", 4500)
        return false, detail
    end

    notifications.smart_power_management_changed(target)
    return true, target
end

function M.get_interval_ms()
    return INTERVAL_MS
end

if type(hl.on) == "function" then
    hl.on("config.unload", M.stop)
end

return M
