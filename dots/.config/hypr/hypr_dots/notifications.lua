local vars = require("hypr_dots.variables")

local M = {}

-- Keep compositor notifications visually consistent across all modules.
M.font_size = 16
M.default_timeout = 2200
M.default_icon = "info"

local policy_config = type(vars.smart_power_policy) == "table" and vars.smart_power_policy or {}
M.power_mode_notifications_enabled = policy_config.notify_power_mode_changes ~= false

local POWER_MODE_LABELS = {
    ["performance"] = "Performance",
    ["balanced"] = "Balanced",
    ["power-saver"] = "Power Saver",
}

function M.show(message, icon, timeout)
    local options = {
        text = tostring(message or ""),
        timeout = tonumber(timeout) or M.default_timeout,
        icon = icon or M.default_icon,
        color = 0,
        font_size = M.font_size,
    }

    local ok, result = pcall(function()
        return hl.notification.create(options)
    end)

    if not ok then
        return false, result
    end
    if result == false then
        return false, "Hyprland rejected the notification"
    end

    return true, result
end

function M.smart_power_management_changed(enabled)
    local state = enabled == true
    local message = state
        and "Smart battery management enabled\nAutomatic power-profile and brightness control resumed"
        or "Smart battery management disabled\nAutomatic power-profile and brightness changes paused; current settings are unchanged"
    return M.show(message, state and "info" or "warn", 3000)
end

function M.power_mode_changed(profile, battery_percent, plugged)
    if not M.power_mode_notifications_enabled then return false, "disabled" end

    local label = POWER_MODE_LABELS[profile]
    if not label then return false, "unsupported power profile" end

    local details = {}
    local percent = tonumber(battery_percent)
    if percent and percent == percent and percent ~= math.huge and percent ~= -math.huge then
        percent = math.max(0, math.min(100, math.floor(percent + 0.5)))
        details[#details + 1] = "Battery " .. tostring(percent) .. "%"
    end
    if plugged == true then
        details[#details + 1] = "AC connected"
    elseif percent then
        details[#details + 1] = "On battery"
    end

    local message = "Smart power switched to " .. label
    if #details > 0 then
        message = message .. "\n" .. table.concat(details, " · ")
    end

    local icon = profile == "power-saver" and "warn" or "info"
    return M.show(message, icon, 3800)
end

return M
