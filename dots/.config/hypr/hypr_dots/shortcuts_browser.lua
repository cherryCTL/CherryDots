local M = require("hypr_dots.variables")

-- ╭──────────────────────────────────────────────────────────────────────╮
-- │ BROWSER SHORTCUT MAP                                                  │
-- │ Edit keys and target actions here. Implementation helpers are below.  │
-- ╰──────────────────────────────────────────────────────────────────────╯

local BROWSER_SHORTCUTS = {
    -- Scroll / page navigation
    { key = "H", target_mods = "", target_key = "LEFT" },
    { key = "J", target_mods = "", target_key = "NEXT" },
    { key = "K", target_mods = "", target_key = "PRIOR" },
    { key = "L", target_mods = "", target_key = "RIGHT" },
    { key = "LEFT", target_mods = "", target_key = "LEFT" },
    { key = "DOWN", target_mods = "", target_key = "NEXT" },
    { key = "UP", target_mods = "", target_key = "PRIOR" },
    { key = "RIGHT", target_mods = "", target_key = "RIGHT" },

    -- Browser history
    { key = "H", extra_mods = "SHIFT", target_mods = "ALT", target_key = "LEFT" },
    { key = "L", extra_mods = "SHIFT", target_mods = "ALT", target_key = "RIGHT" },
    { key = "LEFT", extra_mods = "SHIFT", target_mods = "ALT", target_key = "LEFT" },
    { key = "RIGHT", extra_mods = "SHIFT", target_mods = "ALT", target_key = "RIGHT" },

    -- Reload
    { key = "R", target_mods = "", target_key = "F5" },
    { key = "R", extra_mods = "SHIFT", target_mods = "CTRL SHIFT", target_key = "R" },

    -- Tabs
    { key = "W", target_mods = "CTRL", target_key = "T" },
    { key = "Q", target_mods = "CTRL", target_key = "W" },
    { key = "Q", extra_mods = "SHIFT", target_mods = "CTRL SHIFT", target_key = "T" },
}

-- Focus tabs 1-8 with the second modifier only (no redundant Shift aliases).
for i = 1, 8 do
    local key = tostring(i)
    BROWSER_SHORTCUTS[#BROWSER_SHORTCUTS + 1] = {
        key = key,
        target_mods = "CTRL",
        target_key = key,
    }
end

-- Focus the last tab (Ctrl+9).
BROWSER_SHORTCUTS[#BROWSER_SHORTCUTS + 1] = {
    key = "9",
    target_mods = "CTRL",
    target_key = "9",
}


-- ╭──────────────────────────────────────────────────────────────────────╮
-- │ IMPLEMENTATION                                                        │
-- ╰──────────────────────────────────────────────────────────────────────╯

local function command_name(command)
    if type(command) ~= "string" or command == "" then
        return nil
    end

    -- Launch variables may prepend commands such as:
    -- "hyprctl switchxkblayout all 0 && brave-origin ...".
    -- Extract the executable after the final shell-chain separator.
    local launch_command = command:match("^.*&&%s*(.+)$") or command
    local executable = launch_command:match("^%s*([^%s]+)")

    if not executable then
        return nil
    end

    executable = executable:gsub("^['\"]", ""):gsub("['\"]$", "")
    local basename = executable:match("([^/]+)$") or executable
    return basename:lower()
end

local function matches_browser(window)
    if not window then
        return false
    end

    -- Check both current and initial class to cover apps whose class changes
    -- after mapping. All Brave profiles normally share the same app class.
    local classes = {}
    if type(window.class) == "string" and window.class ~= "" then
        classes[#classes + 1] = window.class
    end
    if type(window.initialClass) == "string" and window.initialClass ~= "" then
        classes[#classes + 1] = window.initialClass
    end
    local commands = { M.browser, M.browser2, M.browser_private }

    for _, raw_class in ipairs(classes) do
        if type(raw_class) == "string" and raw_class ~= "" then
            local class = raw_class:lower()

            for _, command in ipairs(commands) do
                local name = command_name(command)
                if name then
                    local candidates = { name }

                    -- brave-origin is the launcher; Brave's Wayland/XWayland
                    -- class is commonly brave-browser (or simply brave).
                    if name == "brave-origin" then
                        candidates[#candidates + 1] = "brave-browser"
                        candidates[#candidates + 1] = "brave"
                    end

                    for _, candidate in ipairs(candidates) do
                        if class == candidate or class:find(candidate, 1, true) then
                            return true
                        end
                    end
                end
            end
        end
    end

    return false
end

local function create_browser_bind(shortcut)
    local modifiers = M.secendMod

    if shortcut.extra_mods and shortcut.extra_mods ~= "" then
        modifiers = modifiers .. " + " .. shortcut.extra_mods
    end

    -- Keep the binding registered at all times. Checking the focused window
    -- inside the callback avoids focus-event races caused by enabling and
    -- disabling bindings while switching between Brave and other apps.
    hl.bind(
        modifiers .. " + " .. shortcut.key,
        function()
            local active_window = hl.get_active_window()
            if not matches_browser(active_window) then
                -- With auto_consuming, this returns the original keypress to
                -- the focused app instead of stealing Alt+R from other apps.
                return { ok = false }
            end

            -- Hyprland's send_shortcut dispatcher expects a window selector
            -- string, not the Lua window object returned by get_active_window().
            -- Resolve the currently focused window when the synthetic shortcut
            -- is dispatched.
            return hl.dispatch(hl.dsp.send_shortcut({
                mods = shortcut.target_mods or "",
                key = shortcut.target_key,
                window = "activewindow",
            }))
        end,
        { auto_consuming = true }
    )
end

local function setup_browser_shortcuts()
    for _, shortcut in ipairs(BROWSER_SHORTCUTS) do
        create_browser_bind(shortcut)
    end
end

setup_browser_shortcuts()

return M
