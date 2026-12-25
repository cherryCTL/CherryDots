local vars = require("hypr_dots.variables")
local shortcut_keys = require("hypr_dots.shortcut_keys")
local notifications = require("hypr_dots.notifications")

-- ╭──────────────────────────────────────────────────────────────────────╮
-- │ IN-APP SHORTCUTS                                                     │
-- │ Every chord starts with secendMod and is registered only once.      │
-- │ App-specific routes decide what the same chord does in each app.    │
-- ╰──────────────────────────────────────────────────────────────────────╯

local function send(key, mods)
    return {
        key = key,
        mods = mods or {},
    }
end

local function route(key, mods, action, value, directional)
    return {
        key = key,
        mods = mods or {},
        action = action,
        value = value,
        directional = directional ~= false,
    }
end

-- Browser routes ---------------------------------------------------------
-- Define directional actions once with arrows; shortcut_keys.lua generates
-- the equivalent H/J/K/L chords automatically (and also supports HJKL-first routes).
local BROWSER_SHORTCUTS = {
    -- Navigation and scrolling
    route("LEFT", nil, "send", send("LEFT")),
    route("DOWN", nil, "send", send("NEXT")),
    route("UP", nil, "send", send("PRIOR")),
    route("RIGHT", nil, "send", send("RIGHT")),

    -- Browser history
    route("LEFT", { "SHIFT" }, "send", send("LEFT", { "ALT" })),
    route("RIGHT", { "SHIFT" }, "send", send("RIGHT", { "ALT" })),

    -- Reload
    route("R", nil, "send", send("F5")),
    route("R", { "SHIFT" }, "send", send("R", { "CTRL", "SHIFT" })),

    -- Tabs
    route("W", nil, "send", send("T", { "CTRL" })),
    route("Q", nil, "send", send("W", { "CTRL" })),
    route("Q", { "SHIFT" }, "send", send("T", { "CTRL", "SHIFT" })),
}

for index = 1, 9 do
    local key = tostring(index)
    BROWSER_SHORTCUTS[#BROWSER_SHORTCUTS + 1] = route(
        key,
        nil,
        "send",
        send(key, { "CTRL" })
    )
end

-- VLC display scaling uses its built-in oldrc interface. Bash is invoked
-- only when a VLC scale shortcut is pressed; no helper process stays alive.
local VLC_SCALE_SCRIPT = [=[
set -euo pipefail

action="${1:-}"
port=4212
state_dir="${XDG_RUNTIME_DIR:-${HOME}/.cache}"
state_file="${state_dir}/hyprland-vlc-scale.state"
lock_file="${state_file}.lock"

notify() {
    local icon="$1"
    local message="$2"
    hyprctl notify "$icon" 1700 0 "fontsize:16 $message" >/dev/null 2>&1 || true
}

if ! mkdir -p "$state_dir"; then
    notify 3 "VLC: cannot create the scale state directory"
    exit 1
fi

# flock avoids stale mkdir locks if a key action is interrupted.
exec 9>"$lock_file"
if ! flock -w 1 9; then
    notify 3 "VLC: aspect adjustment is busy; try again"
    exit 1
fi

scale_x=100
scale_y=100
if [[ -r "$state_file" ]]; then
    read -r saved_x saved_y < "$state_file" || true
    [[ "${saved_x:-}" =~ ^[0-9]+$ ]] && scale_x="$saved_x"
    [[ "${saved_y:-}" =~ ^[0-9]+$ ]] && scale_y="$saved_y"
fi

if (( scale_x < 20 || scale_x > 400 )); then scale_x=100; fi
if (( scale_y < 20 || scale_y > 400 )); then scale_y=100; fi

case "$action" in
    width-down)
        old_value=$scale_x
        scale_x=$((scale_x - 5))
        axis="Width"
        ;;
    width-up)
        old_value=$scale_x
        scale_x=$((scale_x + 5))
        axis="Width"
        ;;
    height-down)
        old_value=$scale_y
        scale_y=$((scale_y - 5))
        axis="Height"
        ;;
    height-up)
        old_value=$scale_y
        scale_y=$((scale_y + 5))
        axis="Height"
        ;;
    reset)
        if ! exec 3<>"/dev/tcp/127.0.0.1/${port}"; then
            notify 3 "VLC RC unavailable: enable oldrc in vlcrc and restart VLC"
            exit 1
        fi
        printf 'vratio 0:0\nvzoom 1\nlogout\n' >&3
        exec 3>&-
        printf '100 100\n' > "${state_file}.tmp.$$"
        mv -f "${state_file}.tmp.$$" "$state_file"
        notify 5 "VLC: original aspect ratio restored · X 100% / Y 100%"
        exit 0
        ;;
    *)
        exit 2
        ;;
esac

if (( scale_x < 20 )); then scale_x=20; fi
if (( scale_x > 400 )); then scale_x=400; fi
if (( scale_y < 20 )); then scale_y=20; fi
if (( scale_y > 400 )); then scale_y=400; fi

if [[ "$axis" == "Width" ]]; then
    change=$((scale_x - old_value))
else
    change=$((scale_y - old_value))
fi

if ! exec 3<>"/dev/tcp/127.0.0.1/${port}"; then
    notify 3 "VLC RC unavailable: enable oldrc in vlcrc and restart VLC"
    exit 1
fi

# Get the current stream dimensions; prefer VLC's display resolution when
# available, then fall back to video/stream resolution labels.
printf 'info\n' >&3
best_priority=0
video_width=0
video_height=0
line_count=0
# Bound the whole VLC response, not just each individual read. A slow or
# stalled RC connection must not leave a background helper alive for up to
# 100 seconds when repeated in-app shortcuts are pressed.
response_deadline=$((SECONDS + 3))
response_timed_out=0
while (( line_count < 100 )); do
    remaining=$((response_deadline - SECONDS))
    if (( remaining <= 0 )); then
        response_timed_out=1
        break
    fi

    line_count=$((line_count + 1))
    if ! IFS= read -r -t "$remaining" line <&3; then
        (( SECONDS >= response_deadline )) && response_timed_out=1
        break
    fi
    line="${line//$'\r'/}"
    lower_line="${line,,}"
    priority=0

    if [[ "$lower_line" == *"display resolution"* ]]; then
        priority=3
    elif [[ "$lower_line" == *"video resolution"* ]]; then
        priority=2
    elif [[ "$lower_line" == *"resolution"* ]]; then
        priority=1
    fi

    if [[ "$line" =~ ([0-9]{2,5})[[:space:]]*[xX×][[:space:]]*([0-9]{2,5}) ]]; then
        (( priority == 0 )) && priority=1
        if (( priority > best_priority )); then
            video_width="${BASH_REMATCH[1]}"
            video_height="${BASH_REMATCH[2]}"
            best_priority="$priority"
        fi
    fi

    [[ "$lower_line" == *"end of stream info"* ]] && break
done

if (( video_width == 0 || video_height == 0 )); then
    printf 'logout\n' >&3 || true
    exec 3>&-
    if (( response_timed_out )); then
        notify 3 "VLC: timed out waiting for stream info; try again"
    else
        notify 3 "VLC: video resolution unavailable; open a video first"
    fi
    exit 1
fi

ratio_num=$((video_width * scale_x))
ratio_den=$((video_height * scale_y))
printf 'vratio %d:%d\nlogout\n' "$ratio_num" "$ratio_den" >&3
exec 3>&-

printf '%s %s\n' "$scale_x" "$scale_y" > "${state_file}.tmp.$$"
mv -f "${state_file}.tmp.$$" "$state_file"

ratio_hundredths=$(((ratio_num * 100 + ratio_den / 2) / ratio_den))
ratio_whole=$((ratio_hundredths / 100))
ratio_fraction=$((ratio_hundredths % 100))
ratio_text="$(printf '%d.%02d:1' "$ratio_whole" "$ratio_fraction")"

if (( change > 0 )); then
    change_text="+${change}%"
elif (( change < 0 )); then
    change_text="${change}%"
else
    change_text="limit reached"
fi

notify 1 "VLC: ${axis} ${change_text} · AR ${ratio_text} · X ${scale_x}% / Y ${scale_y}%"
]=]

local function shell_quote(value)
    return "'" .. tostring(value):gsub("'", "'\\''") .. "'"
end

local function run_vlc_scale(action)
    local command = "bash -c " .. shell_quote(VLC_SCALE_SCRIPT) .. " -- " .. shell_quote(action)
    return hl.dispatch(hl.dsp.exec_cmd(command))
end

-- App matching -----------------------------------------------------------
local function command_name(command)
    if type(command) ~= "string" or command == "" then
        return nil
    end

    local launch_command = command:match("^.*&&%s*(.+)$") or command
    local executable = launch_command:match("^%s*([^%s]+)")
    if not executable then
        return nil
    end

    executable = executable:gsub("^['\"]", ""):gsub("['\"]$", "")
    local basename = executable:match("([^/]+)$") or executable
    return basename:lower()
end

local function class_matches(window, markers)
    local window_type = type(window)
    if window_type ~= "userdata" and window_type ~= "table" then return false end

    -- Window userdata may become stale between the active-window query and
    -- property access. Read both native fields inside pcall so the route can
    -- safely no-op instead of throwing from an expired HL.Window handle.
    local properties_ok, class_value, initial_class_value = pcall(function()
        local class = window.class
        local initial_class = window.initial_class
        -- Keep compatibility with third-party mocks/wrappers that used camelCase;
        -- Hyprland 0.57's native HL.Window property is initial_class.
        if type(initial_class) ~= "string" then
            initial_class = window.initialClass
        end
        return class, initial_class
    end)
    if not properties_ok then return false end
    local class = type(class_value) == "string" and class_value:lower() or ""
    local initial_class = type(initial_class_value) == "string"
        and initial_class_value:lower() or ""

    for _, marker in ipairs(markers) do
        if class == marker or class:find(marker, 1, true)
            or initial_class == marker or initial_class:find(marker, 1, true) then
            return true
        end
    end
    return false
end

local function normalize_markers(names)
    local markers, seen = {}, {}
    for _, name in ipairs(names) do
        if type(name) == "string" and name ~= "" then
            local marker = name:lower()
            if not seen[marker] then
                markers[#markers + 1] = marker
                seen[marker] = true
            end
        end
    end
    return markers
end

local function class_matcher(names)
    -- Normalize static class aliases once at config load, not on every keypress.
    local markers = normalize_markers(names)
    return function(window)
        return class_matches(window, markers)
    end
end

-- Resolve configured browser executable names once at config load. The
-- previous matcher parsed launcher command strings and allocated candidate
-- tables on every app-scoped key press.
local browser_class_markers = {}
do
    local seen = {}
    for _, command in ipairs({ vars.browser, vars.browser2, vars.browser_private }) do
        local name = command_name(command)
        if name then
            local candidates = { name }
            if name == "brave-origin" then
                candidates[#candidates + 1] = "brave-browser"
                candidates[#candidates + 1] = "brave"
            end
            for _, candidate in ipairs(candidates) do
                if not seen[candidate] then
                    browser_class_markers[#browser_class_markers + 1] = candidate
                    seen[candidate] = true
                end
            end
        end
    end
end

local function matches_browser(window)
    -- Avoid allocating a temporary class list on every browser shortcut.
    return class_matches(window, browser_class_markers)
end

-- VLC routes --------------------------------------------------------------
local VLC_SHORTCUTS = {
    -- Aspect-ratio scaling: each arrow route also receives its H/J/K/L alias.
    route("LEFT", nil, "vlc_scale", "width-down"),
    route("RIGHT", nil, "vlc_scale", "width-up"),
    route("DOWN", nil, "vlc_scale", "height-down"),
    route("UP", nil, "vlc_scale", "height-up"),
    route("BACKSPACE", nil, "vlc_scale", "reset"),

    -- VLC has no native previous/next subtitle-cue command. Consume these
    -- chords so the VLC default long-seek binding is not triggered.
    route("LEFT", { "CTRL" }, "vlc_subtitle_seek", -1),
    route("RIGHT", { "CTRL" }, "vlc_subtitle_seek", 1),

    -- VLC 3 has no equivalent to mpv's runtime five-color cycle. Keep the
    -- original slash shortcut app-scoped and explain the limitation on press.
    route("SLASH", nil, "vlc_subtitle_color", nil, false),

    -- Subtitle position (same action on Arrow Up/Down and K/J).
    route("UP", { "CTRL" }, "send", send("UP", { "CTRL" })),
    route("DOWN", { "CTRL" }, "send", send("DOWN", { "CTRL" })),

    -- Subtitle synchronization (same action on Left/Right and H/L).
    route("LEFT", { "CTRL", "SHIFT" }, "send", send("LEFT", { "CTRL", "SHIFT" })),
    route("RIGHT", { "CTRL", "SHIFT" }, "send", send("RIGHT", { "CTRL", "SHIFT" })),

    -- Text-size actions are literal keys, not directional aliases. Shift is
    -- part of the Hyprland trigger so Ctrl+Alt+K does not collide with Ctrl+Up's K alias.
    route("G", { "CTRL", "SHIFT" }, "send", send("G", { "CTRL", "ALT" }), false),
    route("K", { "CTRL", "SHIFT" }, "send", send("K", { "CTRL", "ALT" }), false),
    route("0", { "CTRL", "SHIFT" }, "send", send("0", { "CTRL", "ALT" }), false),
}

-- Add a new app by defining its matcher and shortcuts here. The router below
-- automatically shares any matching chord while keeping one Hyprland bind.
local APPLICATIONS = {
    {
        name = "Browser",
        matches = matches_browser,
        shortcuts = BROWSER_SHORTCUTS,
    },
    {
        name = "VLC",
        matches = class_matcher({ "vlc" }),
        shortcuts = VLC_SHORTCUTS,
    },
    -- Example:
    -- {
    --     name = "Kate",
    --     matches = class_matcher({ "kate", "org.kde.kate" }),
    --     shortcuts = {
    --         route("J", nil, "send", send("DOWN")),
    --         route("K", nil, "send", send("UP")),
    --     },
    -- },
}

-- Shared chord construction ------------------------------------------------
local function append_modifiers(target, seen, source)
    if type(source) == "string" then
        for modifier in source:gmatch("[^%s+]+") do
            local normalized = modifier:upper()
            if not seen[normalized] then
                target[#target + 1] = normalized
                seen[normalized] = true
            end
        end
    elseif type(source) == "table" then
        for _, modifier in ipairs(source) do
            local normalized = tostring(modifier):upper()
            if normalized ~= "" and not seen[normalized] then
                target[#target + 1] = normalized
                seen[normalized] = true
            end
        end
    end
end

local function normalized_modifiers(...)
    local modifiers = {}
    local seen = {}
    for index = 1, select("#", ...) do
        append_modifiers(modifiers, seen, select(index, ...))
    end
    return modifiers
end

local function trigger_chord(shortcut)
    local modifiers = normalized_modifiers(vars.secendMod, shortcut.mods)
    if #modifiers == 0 then
        return shortcut.key
    end
    return table.concat(modifiers, " + ") .. " + " .. shortcut.key
end

local function send_modifiers(mods)
    return table.concat(normalized_modifiers(mods), " ")
end


-- Build one binding per chord. Each app expands directional routes into the
-- Arrow/HJKL pair. The app scope prevents unrelated programs from sharing actions.
local function deep_equal(left, right)
    if type(left) ~= type(right) then
        return false
    end
    if type(left) ~= "table" then
        return left == right
    end

    for key, value in pairs(left) do
        if not deep_equal(value, right[key]) then
            return false
        end
    end
    for key in pairs(right) do
        if left[key] == nil then
            return false
        end
    end
    return true
end

local function same_route(left, right)
    return left.action == right.action
        and deep_equal(left.mods, right.mods)
        and deep_equal(left.value, right.value)
end

local function copy_route_with_key(shortcut, key)
    local copy = {}
    for field, value in pairs(shortcut) do
        copy[field] = value
    end
    copy.key = key
    return copy
end


local bindings = {}
local binding_order = {}

for _, app in ipairs(APPLICATIONS) do
    local app_routes = {}

    for _, shortcut in ipairs(app.shortcuts) do
        for _, key in ipairs(shortcut_keys.equivalents(shortcut.key, shortcut.directional)) do
            local expanded = copy_route_with_key(shortcut, key)
            local chord = trigger_chord(expanded)
            
            local existing = app_routes[chord]

            if existing then
                assert(
                    same_route(existing, expanded),
                    "Conflicting in-app shortcuts for " .. app.name .. ": " .. chord
                )
            else
                app_routes[chord] = expanded

                if not bindings[chord] then
                    bindings[chord] = {}
                    binding_order[#binding_order + 1] = chord
                end

                bindings[chord][#bindings[chord] + 1] = {
                    app = app,
                    shortcut = expanded,
                }
            end
        end
    end
end

local function notify(message, icon, timeout)
    notifications.show(message, icon or "info", timeout or 2200)
    return { ok = true }
end

local ACTION_HANDLERS = {
    vlc_scale = function(shortcut)
        return run_vlc_scale(shortcut.value)
    end,

    vlc_subtitle_seek = function(shortcut)
        local direction = shortcut.value < 0 and "previous" or "next"
        return notify(
            "VLC does not support jumping to the " .. direction .. " subtitle cue",
            "warn",
            2600
        )
    end,

    vlc_subtitle_color = function()
        return notify(
            "VLC has no built-in runtime subtitle color cycle; the default text color is white",
            "warn",
            3000
        )
    end,
}

local function normalize_auto_consuming_result(result)
    -- Hyprland's auto_consuming bind contract reads an `ok` field from the
    -- action result. hl.dispatch() may return a boolean, while local handlers
    -- already return the documented result table. Never leak `false` directly:
    -- without { ok = false } the shortcut may be consumed despite a failed action.
    if result == false then
        return { ok = false }
    end
    if type(result) == "table" then
        if result.ok == false then
            return result
        end
        if result.ok == true then
            return result
        end
    end
    -- A nil result is treated as success because Hyprland's own documented
    -- auto-consuming example dispatches without returning hl.dispatch's value.
    return { ok = true }
end

local function dispatch_shortcut(shortcut)
    if shortcut.action == "send" and shortcut.value then
        return normalize_auto_consuming_result(hl.dispatch(hl.dsp.send_shortcut({
            mods = send_modifiers(shortcut.value.mods),
            key = shortcut.value.key,
            window = "activewindow",
        })))
    end

    local handler = ACTION_HANDLERS[shortcut.action]
    if handler then
        return normalize_auto_consuming_result(handler(shortcut))
    end

    return { ok = false }
end

for _, chord in ipairs(binding_order) do
    local routes = bindings[chord]
    shortcut_keys.register(chord, function()
        local active_ok, active_window = pcall(hl.get_active_window)
        local active_type = type(active_window)
        if not active_ok or (active_type ~= "userdata" and active_type ~= "table") then
            return { ok = false, error = "active window is unavailable" }
        end

        for _, entry in ipairs(routes) do
            local match_ok, matches = pcall(entry.app.matches, active_window)
            if match_ok and matches then
                local dispatch_ok, result = pcall(dispatch_shortcut, entry.shortcut)
                if dispatch_ok then return result end
                if type(hl.print) == "function" then
                    pcall(hl.print, "[HyprDots] in-app shortcut failed:", tostring(result))
                end
                return { ok = false, error = tostring(result) }
            end
        end

        return { ok = false }
    end, { auto_consuming = true })
end

return vars
