local function register_gesture(config, label)
    if hl.gesture(config) == false then
        error("Hyprland rejected gesture: " .. label)
    end
end

register_gesture({
    fingers = 3,
    direction = "vertical",
    action = "workspace",
}, "three-finger workspace swipe")

register_gesture({
    fingers = 4,
    direction = "vertical",
    action = function()
        local ok, result = pcall(hl.exec_cmd, "hyprctl eval 'overview()'")
        if not ok or result == false then
            local detail = ok and "Hyprland refused the Overview command" or tostring(result)
            if type(hl.print) == "function" then
                pcall(hl.print, "HyprDots: failed to dispatch Overview command:", detail)
            end
        end
    end,
}, "four-finger overview")



register_gesture({
    fingers = 3,
    direction = "horizontal",
    action = "scroll_move",
}, "three-finger horizontal scroll")

local gesture_config_result = hl.config({
    gestures = {
        workspace_swipe_invert = false,
    },
})
if gesture_config_result == false then
    error("Hyprland rejected gesture configuration")
end
