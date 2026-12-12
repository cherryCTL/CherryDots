local vars = require("hypr_dots.variables")


-- ╭──────────────────────────────────────────────────────────────────────╮
-- │ WINDOW MANAGEMENT                                                    │
-- ╰──────────────────────────────────────────────────────────────────────╯

-- MainMod + X toggles the running Noctalia bar instances.
local function toggle_noctalia_bar()
    hl.exec_cmd("noctalia msg bar-toggle")
end

hl.bind(vars.mainMod .. " + X", toggle_noctalia_bar)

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

    return workspace and workspace.tiled_layout or nil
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

    hl.bind(chord .. " + C", function()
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

    pcall(function()
        hl.notification.create({
            text = label,
            timeout = 1800,
        })
    end)
end

local function switch_layout(direction)
    local success, _, next_layout = change_layouts(direction)
    if success then
        notify_layout_change(next_layout)
    end
end

hl.bind(vars.mainMod .. " + V", function()
    switch_layout(1)
end)

hl.bind(vars.mainMod .. " + SHIFT + V", function()
    switch_layout(-1)
end)

hl.bind(vars.mainMod .. " + Q", hl.dsp.window.close())

hl.bind(
    vars.mainMod .. " + W",
    hl.dsp.window.fullscreen({
        mode = "fullscreen",
        action = "toggle",
    })
)

hl.bind(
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
    local workspace = hl.get_active_special_workspace() or hl.get_active_workspace()
    if not workspace then
        return
    end

    local windows = hl.get_workspace_windows(workspace)
    if type(windows) ~= "table" or next(windows) == nil then
        return
    end

    local floating_windows = {}
    local tiled_windows = {}

    for _, window in pairs(windows) do
        if window.floating then
            floating_windows[#floating_windows + 1] = window
        else
            tiled_windows[#tiled_windows + 1] = window
        end
    end

    -- Use explicit set/unset actions. Never toggle windows individually:
    -- a mixed workspace always ends with every window tiled.
    local target_windows = #floating_windows > 0 and floating_windows or tiled_windows
    local action = #floating_windows > 0 and "unset" or "set"

    for _, window in ipairs(target_windows) do
        hl.dispatch(hl.dsp.window.float({
            action = action,
            window = window,
        }))
    end
end

hl.bind(vars.mainMod .. " + SHIFT + Z", toggle_workspace_floating)

hl.bind(vars.mainMod .. " + z", function()
    local w = hl.get_active_window()
    if w == nil then return end
    local was_floating = w.floating
    hl.dispatch(hl.dsp.window.float({ action = "toggle" }))
    if not was_floating then
        hl.dispatch(hl.dsp.window.resize({ x = 1280, y = 720 }))
        hl.dispatch(hl.dsp.window.center())
    end
end)

-- ╭──────────────────────────────────────────────────────────────────────╮
-- │ FOCUS                                                                │
-- ╰──────────────────────────────────────────────────────────────────────╯

-- Arrow keys
hl.bind(vars.mainMod .. " + left", hl.dsp.focus({ direction = "left" }))
hl.bind(vars.mainMod .. " + right", hl.dsp.focus({ direction = "right" }))
hl.bind(vars.mainMod .. " + up", hl.dsp.focus({ direction = "up" }))
hl.bind(vars.mainMod .. " + down", hl.dsp.focus({ direction = "down" }))

-- Vim keys
hl.bind(vars.mainMod .. " + h", hl.dsp.focus({ direction = "left" }))
hl.bind(vars.mainMod .. " + l", hl.dsp.focus({ direction = "right" }))
hl.bind(vars.mainMod .. " + k", hl.dsp.focus({ direction = "up" }))
hl.bind(vars.mainMod .. " + j", hl.dsp.focus({ direction = "down" }))


-- ╭──────────────────────────────────────────────────────────────────────╮
-- │ MOVE WINDOWS                                                         │
-- ╰──────────────────────────────────────────────────────────────────────╯

-- Arrow keys
hl.bind(
    vars.mainMod .. " + SHIFT + left",
    hl.dsp.window.move({ direction = "left" })
)

hl.bind(
    vars.mainMod .. " + SHIFT + right",
    hl.dsp.window.move({ direction = "right" })
)

hl.bind(
    vars.mainMod .. " + SHIFT + up",
    hl.dsp.window.move({ direction = "up" })
)

hl.bind(
    vars.mainMod .. " + SHIFT + down",
    hl.dsp.window.move({ direction = "down" })
)

-- Vim keys
hl.bind(
    vars.mainMod .. " + SHIFT + h",
    hl.dsp.window.move({ direction = "left" })
)

hl.bind(
    vars.mainMod .. " + SHIFT + l",
    hl.dsp.window.move({ direction = "right" })
)

hl.bind(
    vars.mainMod .. " + SHIFT + k",
    hl.dsp.window.move({ direction = "up" })
)

hl.bind(
    vars.mainMod .. " + SHIFT + j",
    hl.dsp.window.move({ direction = "down" })
)


-- ╭──────────────────────────────────────────────────────────────────────╮
-- │ RESIZE WINDOWS                                                       │
-- ╰──────────────────────────────────────────────────────────────────────╯

-- Arrow keys
hl.bind(
    vars.mainMod .. " + CTRL + left",
    hl.dsp.window.resize({ x = -100, y = 0, relative = true })
)

hl.bind(
    vars.mainMod .. " + CTRL + right",
    hl.dsp.window.resize({ x = 100, y = 0, relative = true })
)

hl.bind(
    vars.mainMod .. " + CTRL + up",
    hl.dsp.window.resize({ x = 0, y = -100, relative = true })
)

hl.bind(
    vars.mainMod .. " + CTRL + down",
    hl.dsp.window.resize({ x = 0, y = 100, relative = true })
)

-- Vim keys
hl.bind(
    vars.mainMod .. " + CTRL + h",
    hl.dsp.window.resize({ x = -100, y = 0, relative = true })
)

hl.bind(
    vars.mainMod .. " + CTRL + l",
    hl.dsp.window.resize({ x = 100, y = 0, relative = true })
)

hl.bind(
    vars.mainMod .. " + CTRL + k",
    hl.dsp.window.resize({ x = 0, y = -100, relative = true })
)

hl.bind(
    vars.mainMod .. " + CTRL + j",
    hl.dsp.window.resize({ x = 0, y = 100, relative = true })
)


-- ╭──────────────────────────────────────────────────────────────────────╮
-- │ WORKSPACES                                                           │
-- ╰──────────────────────────────────────────────────────────────────────╯

for i = 1, 10 do
    local key = i % 10

    hl.bind(
        vars.mainMod .. " + " .. key,
        hl.dsp.focus({ workspace = i })
    )

    hl.bind(
        vars.mainMod .. " + SHIFT + " .. key,
        hl.dsp.window.move({ workspace = i })
    )
end

-- Scroll through existing workspaces
hl.bind(
    vars.mainMod .. " + mouse_down",
    hl.dsp.focus({ workspace = "e+1" })
)

hl.bind(
    vars.mainMod .. " + mouse_up",
    hl.dsp.focus({ workspace = "e-1" })
)

-- Cycle through open windows
hl.bind(
    vars.mainMod .. " + SHIFT + mouse_down",
    hl.dsp.focus({ direction = "right" })
)

hl.bind(
    vars.mainMod .. " + SHIFT + mouse_up",
    hl.dsp.focus({ direction = "left" })
)

hl.bind(
    vars.mainMod .. "+ CTRL + ALT + j",
    hl.dsp.focus({ workspace = "e+1" })
)

hl.bind(
    vars.mainMod .. "+ CTRL + ALT + K",
    hl.dsp.focus({ workspace = "e-1" })
)

hl.bind(
    vars.mainMod .. "+ CTRL + ALT + down",
    hl.dsp.focus({ workspace = "e+1" })
)

hl.bind(
    vars.mainMod .. "+ CTRL + ALT + up",
    hl.dsp.focus({ workspace = "e-1" })
)


-- ╭──────────────────────────────────────────────────────────────────────╮
-- │ MOUSE                                                                  │
-- ╰──────────────────────────────────────────────────────────────────────╯

hl.bind(
    vars.mainMod .. " + mouse:272",
    hl.dsp.window.drag(),
    { mouse = true }
)

hl.bind(
    vars.mainMod .. " + mouse:273",
    hl.dsp.window.resize(),
    { mouse = true }
)

