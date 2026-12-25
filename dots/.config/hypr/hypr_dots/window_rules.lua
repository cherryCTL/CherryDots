local function register_window_rule(rule)
    local result = hl.window_rule(rule)
    if result == false then
        error("Hyprland rejected window rule " .. tostring(rule.name or "(unnamed)"))
    end
end

-- Ignore maximize requests from all apps.
register_window_rule({
    name = "suppress-maximize-events",
    match = {
        class = ".*",
    },

    suppress_event = "maximize",
})



-- Fix some dragging issues with XWayland
register_window_rule({
    name = "fix-xwayland-drags",

    match = {
        class      = "^$",
        title      = "^$",
        xwayland   = true,
        float      = true,
        fullscreen = false,
        pin        = false,
    },

    no_focus = true,
})


-- Hyprland-run window rule
register_window_rule({
    name = "move-hyprland-run",
    match = {
        class = "hyprland-run",
    },

    move  = "20 monitor_h-120",
    float = true,
})



register_window_rule({
    name = "ab-download-manager",
    match = {
        class = "^com-abdownloadmanager-desktop-AppKt$",
    },
    float = true,
    center = true,
})

register_window_rule({
    name = "telegram-media-viewer",
    match = {
        class = "^org\\.telegram\\.desktop$",
        title = "^Media viewer$",
    },
    float = true,
    size = "900 900",
})




register_window_rule({
    match = { class = "mpv" },
    opacity = "1.0 override 1.0 override",
    
})

register_window_rule({
    match = { class = "scrcpy" },
    opacity = "1.0 override 1.0 override",
    fullscreen = false,
    float = true,
    move = "1574 305",
    min_size = {340, 768},
    max_size = {340, 768},
})

register_window_rule({
    name = "luciole-file-picker",
    match = {
        class = "^dev\\.noctalia\\.luciole-chooser$",
    },
    float = true,
    size = { 1300, 820 },
    center = true,
})
