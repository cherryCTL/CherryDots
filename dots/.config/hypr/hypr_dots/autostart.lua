local smart_power = require("hypr_dots.battery_policy")

local function report_start_failure(label, detail)
    if type(hl.print) == "function" then
        pcall(hl.print, "[HyprDots] could not start " .. label .. ": " .. tostring(detail))
    end
end

local function dispatch_start_command(command, label)
    if type(hl.exec_cmd) ~= "function" then
        report_start_failure(label, "Hyprland hl.exec_cmd() is unavailable")
        return false
    end

    local ok, result = pcall(hl.exec_cmd, command)
    if not ok then
        report_start_failure(label, result)
        return false
    end
    if result == false then
        report_start_failure(label, "Hyprland refused to dispatch the command")
        return false
    end
    return true
end

local function start_smart_power_management()
    local ok, started, detail = pcall(smart_power.start)
    if not ok then
        report_start_failure("Smart Battery Policy", started)
        return false
    end
    if started == false then
        report_start_failure("Smart Battery Policy", detail or "start() returned false")
        return false
    end
    return true
end

hl.on("hyprland.start", function()
    -- These are independent services. One failed command must not prevent
    -- the other service or the battery policy from starting.
    dispatch_start_command("systemctl --user start hyprpolkitagent.service", "hyprpolkitagent")
    dispatch_start_command("noctalia", "Noctalia")
    start_smart_power_management()
end)

-- config.unload stops native timers; restart the opt-in policy after reload
-- without relaunching Noctalia or the polkit agent.
hl.on("config.reloaded", start_smart_power_management)
