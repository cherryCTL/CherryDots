local vars = require("hypr_dots.variables")
local shortcut_keys = require("hypr_dots.shortcut_keys")
local notifications = require("hypr_dots.notifications")
local layout_profiles = require("hypr_dots.layouts")

local bind_window = shortcut_keys.register

-- Hyprland exposes HL.Window as userdata, not a plain Lua table. Keep tables
-- accepted for tests and compatible wrappers, but never reject real windows.
local function is_window_object(value)
    local value_type = type(value)
    return value_type == "userdata" or value_type == "table"
end

-- Keep the original Alt+Tab last-window focus behavior.
bind_window("ALT + Tab", hl.dsp.focus({ last = true }))


-- ╭──────────────────────────────────────────────────────────────────────╮
-- │ WINDOW MANAGEMENT                                                    │
-- ╰──────────────────────────────────────────────────────────────────────╯

-- MainMod + X toggles the running Noctalia bar instances.
local function toggle_noctalia_bar()
    local ok, result = pcall(hl.exec_cmd, "noctalia msg bar-toggle")
    if not ok or result == false then
        notifications.show("Could not toggle the Noctalia bar", "warn", 2200)
        return false
    end
    return true
end

bind_window(vars.mainMod .. " + X", toggle_noctalia_bar)

-- Layout Command Hub ---------------------------------------------------------
-- MainMod + C and its modifier variants dispatch actions for the active
-- workspace's tiled layout. Unsupported combinations intentionally do nothing.
local function layout_message(message)
    return function()
        hl.dispatch(hl.dsp.layout(message))
    end
end

local function pseudo_current_window()
    hl.dispatch(hl.dsp.window.pseudo())
end

local layout_hub_actions = {
    dwindle = {
        main = layout_message("togglesplit"),
        shift = pseudo_current_window,
        ctrl = layout_message("swapsplit"),
        alt = layout_message("rotatesplit"),
    },
    scrolling = {
        main = layout_message("colresize +conf"),
        shift = layout_message("colresize -conf"),
        ctrl = layout_message("promote"),
        alt = layout_message("expel"),
        ctrl_shift = layout_message("center"),
    },
    master = {
        -- The former Alt action is promoted to the primary Master shortcut.
        main = layout_message("swapwithmaster master"),
        ctrl = layout_message("addmaster"),
        ctrl_shift = layout_message("focusmaster"),
        -- Preserve the former Main/Shift navigation under less-used chords.
        ctrl_alt = layout_message("cyclenext"),
        ctrl_shift_alt = layout_message("cycleprev"),
    },
    monocle = {
        main = layout_message("cyclenext"),
        shift = layout_message("cycleprev"),
    },
}

local function get_active_tiled_layout()
    local workspace
    local ok, special_workspace = pcall(hl.get_active_special_workspace)
    if ok and special_workspace then
        workspace = special_workspace
    else
        ok, workspace = pcall(hl.get_active_workspace)
        if not ok then
            return nil
        end
    end

    if not workspace then return nil end

    -- HL.Workspace is also a native userdata handle. A workspace can expire
    -- between the query above and reading tiled_layout; treat that as a
    -- transient unavailable layout instead of throwing from a keybind.
    local layout_ok, layout = pcall(function()
        return workspace.tiled_layout
    end)
    if not layout_ok or type(layout) ~= "string" then
        return nil
    end
    return layout
end

local function run_layout_hub_action(action_name)
    local active_layout = get_active_tiled_layout()
    local actions = active_layout and layout_hub_actions[active_layout]
    local action = actions and actions[action_name]

    if type(action) ~= "function" then
        return
    end

    -- Keep unsupported or transient layout errors silent, like the previous
    -- Dwindle-only Win+C guard.
    pcall(action)
end

local function bind_layout_hub(modifier, action_name)
    local chord = vars.mainMod
    if modifier ~= "" then
        chord = chord .. " + " .. modifier
    end

    local full_chord = chord .. " + C"
    
    bind_window(full_chord, function()
        run_layout_hub_action(action_name)
    end)
end

bind_layout_hub("", "main")
bind_layout_hub("SHIFT", "shift")
bind_layout_hub("CTRL", "ctrl")
bind_layout_hub("ALT", "alt")
bind_layout_hub("CTRL + SHIFT", "ctrl_shift")
bind_layout_hub("CTRL + ALT", "ctrl_alt")
bind_layout_hub("CTRL + SHIFT + ALT", "ctrl_shift_alt")

-- Layout switching remains independent from the per-layout command hub.
-- Notify only after a successful change, showing both the previous and new layout.
local layout_labels = {
    dwindle = "Dwindle",
    scrolling = "Scrolling",
    master = "Master",
    monocle = "Monocle",
}

local function notify_layout_change(layout_name)
    local label = layout_labels[layout_name]
    if not label then
        return
    end

    notifications.show("Layout: " .. label, "info", 1800)
end

local function switch_layout(direction)
    local success, _, next_layout, detail = layout_profiles.change(direction)
    if success then
        notify_layout_change(next_layout)
    elseif detail then
        notifications.show("Could not switch layout: " .. tostring(detail), "err", 2500)
    end
end

bind_window(vars.mainMod .. " + V", function()
    switch_layout(1)
end)

bind_window(vars.mainMod .. " + SHIFT + V", function()
    switch_layout(-1)
end)

bind_window(vars.mainMod .. " + Q", hl.dsp.window.close())

bind_window(
    vars.mainMod .. " + W",
    hl.dsp.window.fullscreen({
        mode = "fullscreen",
        action = "toggle",
    })
)

-- Match the original Archive behavior: request client fullscreen while keeping
-- the window in its existing Hyprland layout allocation. This is intentionally
-- sent to every active application instead of switching Chromium/non-Chromium
-- handling or synthesizing F11.
bind_window(
    vars.mainMod .. " + SHIFT + W",
    hl.dsp.window.fullscreen_state({
        internal = 0,
        client = 2,
        action = "toggle",
    }),
    { locked = false }
)

-- Toggle the active workspace as a group:
-- all tiled -> all floating; any floating -> all tiled.
local function toggle_workspace_floating()
    local workspace
    local special_ok, special_workspace = pcall(hl.get_active_special_workspace)
    if special_ok and special_workspace then
        workspace = special_workspace
    else
        local active_ok, active_workspace = pcall(hl.get_active_workspace)
        if not active_ok then return false end
        workspace = active_workspace
    end
    if not workspace then return false end

    local windows_ok, windows = pcall(hl.get_workspace_windows, workspace)
    if not windows_ok or type(windows) ~= "table" or next(windows) == nil then
        return false
    end

    local floating_windows, tiled_windows = {}, {}
    local failed = 0
    for _, window in pairs(windows) do
        if not is_window_object(window) then
            failed = failed + 1
        else
            -- Window userdata may expire between query and property access.
            -- Do not silently classify an unreadable floating state as tiled.
            local state_ok, is_floating = pcall(function() return window.floating end)
            if not state_ok or type(is_floating) ~= "boolean" then
                failed = failed + 1
            elseif is_floating then
                floating_windows[#floating_windows + 1] = window
            else
                tiled_windows[#tiled_windows + 1] = window
            end
        end
    end

    if failed > 0 then
        notifications.show(
            "Could not read the floating state of " .. tostring(failed) .. " window(s); no changes were made",
            "warn",
            2800
        )
        return false
    end

    -- Use explicit set/unset actions. Never toggle windows individually:
    -- a mixed workspace always ends with every window tiled.
    local target_windows = #floating_windows > 0 and floating_windows or tiled_windows
    if #target_windows == 0 then return false end
    local action = #floating_windows > 0 and "unset" or "set"
    local rollback_action = action == "set" and "unset" or "set"

    -- Build every dispatcher before changing the first window. If a Window
    -- userdata expires or a dispatcher builder rejects an item, the workspace
    -- remains untouched rather than being left half-tiled/half-floating.
    local dispatchers = {}
    for index, window in ipairs(target_windows) do
        local builder_ok, dispatcher = pcall(hl.dsp.window.float, {
            action = action,
            window = window,
        })
        if not builder_ok or dispatcher == nil then
            notifications.show(
                "Could not prepare floating state for " .. tostring(index)
                    .. " window(s); no changes were made",
                "warn",
                2800
            )
            return false
        end
        dispatchers[index] = dispatcher
    end

    for index, dispatcher in ipairs(dispatchers) do
        local dispatch_ok, result = pcall(hl.dispatch, dispatcher)
        if not dispatch_ok or result == false then
            -- Best-effort rollback includes the failed item in case dispatch
            -- mutated state before reporting an error.
            local rollback_failures = 0
            for rollback_index = index, 1, -1 do
                local rollback_builder_ok, rollback_dispatcher = pcall(
                    hl.dsp.window.float,
                    { action = rollback_action, window = target_windows[rollback_index] }
                )
                local rollback_dispatch_ok, rollback_result = false, nil
                if rollback_builder_ok and rollback_dispatcher ~= nil then
                    rollback_dispatch_ok, rollback_result = pcall(hl.dispatch, rollback_dispatcher)
                end
                if not rollback_builder_ok or rollback_dispatcher == nil
                    or not rollback_dispatch_ok or rollback_result == false then
                    rollback_failures = rollback_failures + 1
                end
            end

            local message = "Could not update floating state; attempted rollback"
            if rollback_failures > 0 then
                message = message .. " but " .. tostring(rollback_failures) .. " window(s) may remain changed"
            end
            notifications.show(message, "warn", 3200)
            return false
        end
    end
    return true
end

bind_window(vars.mainMod .. " + SHIFT + Z", toggle_workspace_floating)

bind_window(vars.mainMod .. " + z", function()
    local query_ok, window = pcall(hl.get_active_window)
    if not query_ok or not is_window_object(window) then
        return false
    end
    local floating_ok, floating_state = pcall(function() return window.floating end)
    if not floating_ok or type(floating_state) ~= "boolean" then
        notifications.show("Could not read the active window's floating state", "warn", 2400)
        return false
    end

    local function dispatch_window_action(action)
        local action_ok, dispatcher = pcall(action)
        if not action_ok then return false end
        local dispatch_ok, result = pcall(hl.dispatch, dispatcher)
        return dispatch_ok and result ~= false
    end

    local was_floating = floating_state
    if not dispatch_window_action(function()
        return hl.dsp.window.float({ action = "toggle" })
    end) then
        notifications.show("Could not toggle the active window's floating state", "warn", 2400)
        return false
    end

    if not was_floating then
        local resized = dispatch_window_action(function()
            return hl.dsp.window.resize({ x = 1280, y = 720 })
        end)
        local centered = dispatch_window_action(function()
            return hl.dsp.window.center()
        end)
        if not resized or not centered then
            notifications.show("Window floated, but sizing or centering failed", "warn", 2400)
            return false
        end
    end
    return true
end)

-- ╭──────────────────────────────────────────────────────────────────────╮
-- │ FOCUS                                                                │
-- ╰──────────────────────────────────────────────────────────────────────╯

-- Directional bindings are paired centrally: Arrow keys <-> H/J/K/L.
local function bind_directional(modifiers, key, action)
    return shortcut_keys.bind(modifiers, key, action)
end

bind_directional(vars.mainMod, "left", hl.dsp.focus({ direction = "left" }))
bind_directional(vars.mainMod, "right", hl.dsp.focus({ direction = "right" }))
bind_directional(vars.mainMod, "up", hl.dsp.focus({ direction = "up" }))
bind_directional(vars.mainMod, "down", hl.dsp.focus({ direction = "down" }))


-- ╭──────────────────────────────────────────────────────────────────────╮
-- │ MOVE WINDOWS                                                         │
-- ╰──────────────────────────────────────────────────────────────────────╯

bind_directional(vars.mainMod .. " + SHIFT", "left", hl.dsp.window.move({ direction = "left" }))

bind_directional(vars.mainMod .. " + SHIFT", "right", hl.dsp.window.move({ direction = "right" }))

bind_directional(vars.mainMod .. " + SHIFT", "up", hl.dsp.window.move({ direction = "up" }))

bind_directional(vars.mainMod .. " + SHIFT", "down", hl.dsp.window.move({ direction = "down" }))


-- ╭──────────────────────────────────────────────────────────────────────╮
-- │ RESIZE WINDOWS                                                       │
-- ╰──────────────────────────────────────────────────────────────────────╯

bind_directional(vars.mainMod .. " + CTRL", "left", hl.dsp.window.resize({ x = -100, y = 0, relative = true }))

bind_directional(vars.mainMod .. " + CTRL", "right", hl.dsp.window.resize({ x = 100, y = 0, relative = true }))

bind_directional(vars.mainMod .. " + CTRL", "up", hl.dsp.window.resize({ x = 0, y = -100, relative = true }))

bind_directional(vars.mainMod .. " + CTRL", "down", hl.dsp.window.resize({ x = 0, y = 100, relative = true }))


-- ╭──────────────────────────────────────────────────────────────────────╮
-- │ WORKSPACES                                                           │
-- ╰──────────────────────────────────────────────────────────────────────╯

for i = 1, 10 do
    local key = i % 10

    bind_window(
        vars.mainMod .. " + " .. key,
        hl.dsp.focus({ workspace = i })
    )

    bind_window(
        vars.mainMod .. " + SHIFT + " .. key,
        hl.dsp.window.move({ workspace = i })
    )
end

-- Scroll through existing workspaces
bind_window(
    vars.mainMod .. " + mouse_down",
    hl.dsp.focus({ workspace = "e+1" })
)

bind_window(
    vars.mainMod .. " + mouse_up",
    hl.dsp.focus({ workspace = "e-1" })
)

-- Cycle through open windows
bind_window(
    vars.mainMod .. " + SHIFT + mouse_down",
    hl.dsp.focus({ direction = "right" })
)

bind_window(
    vars.mainMod .. " + SHIFT + mouse_up",
    hl.dsp.focus({ direction = "left" })
)

bind_directional(vars.mainMod .. " + CTRL + ALT", "down", hl.dsp.focus({ workspace = "e+1" }))

bind_directional(vars.mainMod .. " + CTRL + ALT", "up", hl.dsp.focus({ workspace = "e-1" }))


-- ╭──────────────────────────────────────────────────────────────────────╮
-- │ MOUSE                                                                  │
-- ╰──────────────────────────────────────────────────────────────────────╯

bind_window(
    vars.mainMod .. " + mouse:272",
    hl.dsp.window.drag(),
    { mouse = true }
)

bind_window(
    vars.mainMod .. " + mouse:273",
    hl.dsp.window.resize(),
    { mouse = true }
)
