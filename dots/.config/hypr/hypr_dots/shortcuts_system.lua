
local vars = require("hypr_dots.variables")

-- Shared notification helper for all live appearance-adjustment shortcuts.
-- This was kept in shortcuts_system.lua before the profile switcher was split
-- into its own module; retain it here so every opacity/gap/blur/rounding bind
-- can continue to report the updated value.
local function appearance_notify(message, icon, timeout)
    hl.notification.create({
        text = message,
        timeout = timeout or 1800,
        icon = icon or "info",
        font_size = 16,
    })
end


hl.bind(
    "XF86AudioRaiseVolume",
    hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"),
    { locked = true, repeating = true }
)

hl.bind(
    "XF86AudioLowerVolume",
    hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),
    { locked = true, repeating = true }
)

hl.bind(
    "XF86AudioMute",
    hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"),
    { locked = true, repeating = true }
)

hl.bind(
    "XF86AudioMicMute",
    hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"),
    { locked = true, repeating = true }
)

-- Keep the physical function-row hotkeys and Super shortcuts in sync.
local function bind_brightness(key, adjustment)
    hl.bind(
        key,
        hl.dsp.exec_cmd("brightnessctl set " .. adjustment),
        { locked = true, repeating = true }
    )
end

-- Lenovo function-row hotkeys (Fn layer):
-- F5 reports XF86MonBrightnessDown -> lock screen.
-- F6 reports XF86MonBrightnessUp   -> brightness down.
-- F7 reports XF86Display           -> brightness up.
hl.bind(
    "XF86MonBrightnessDown",
    hl.dsp.exec_cmd(vars.lock_screen),
    { locked = true }
)

bind_brightness("XF86MonBrightnessUp", "5%-")
bind_brightness("XF86Display", "5%+")


hl.bind(
    vars.mainMod .. " + F1",
    hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"),
    { locked = true }
)

hl.bind(
    vars.mainMod .. " + F2",
    hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),
    { locked = true, repeating = true }
)

hl.bind(
    vars.mainMod .. " + SHIFT + F2",
    hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SOURCE@ 5%-"),
    { locked = true, repeating = true }
)

hl.bind(
    vars.mainMod .. " + F3",
    hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"),
    { locked = true, repeating = true }
)

hl.bind(
    vars.mainMod .. " + SHIFT + F3",
    hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SOURCE@ 5%+"),
    { locked = true, repeating = true }
)

hl.bind(
    vars.mainMod .. " + F4",
    hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"),
    { locked = true, repeating = true }
)

-- Super + function-row shortcuts mirror the physical Fn hotkey actions.
hl.bind(
    vars.mainMod .. " + F5",
    hl.dsp.exec_cmd(vars.lock_screen),
    { locked = true }
)

bind_brightness(vars.mainMod .. " + F6", "5%-")
bind_brightness(vars.mainMod .. " + F7", "5%+")

hl.bind(
    vars.mainMod .. " + SHIFT + F8",
    hl.dsp.exec_cmd(
        "command -v hyprshutdown >/dev/null 2>&1 && hyprshutdown || hyprctl dispatch 'hl.dsp.exit()'"
    )
)


-- Media controls (Super + F-row):
-- F9  -> play/pause
-- F10 -> previous track   | Shift+F10 -> seek backward 10 seconds
-- F11 -> next track       | Shift+F11 -> seek forward 10 seconds
-- F12 -> stop
hl.bind(
    vars.mainMod .. " + F9",
    hl.dsp.exec_cmd("playerctl play-pause"),
    { locked = true }
)

hl.bind(
    vars.mainMod .. " + F10",
    hl.dsp.exec_cmd("playerctl previous"),
    { locked = true }
)

hl.bind(
    vars.mainMod .. " + F11",
    hl.dsp.exec_cmd("playerctl next"),
    { locked = true }
)

hl.bind(
    vars.mainMod .. " + F12",
    hl.dsp.exec_cmd("playerctl stop"),
    { locked = true }
)

hl.bind(
    vars.mainMod .. " + SHIFT + F10",
    hl.dsp.exec_cmd("playerctl position 10-"),
    { locked = true, repeating = true }
)

hl.bind(
    vars.mainMod .. " + SHIFT + F11",
    hl.dsp.exec_cmd("playerctl position 10+"),
    { locked = true, repeating = true }
)

-- Fn-layer alternatives. On Lenovo keyboards these physical Fn shortcuts
-- normally arrive as XF86Audio* keysyms; Super is still required here.
hl.bind(
    vars.mainMod .. " + XF86AudioPlay",
    hl.dsp.exec_cmd("playerctl play-pause"),
    { locked = true }
)

hl.bind(
    vars.mainMod .. " + XF86AudioPause",
    hl.dsp.exec_cmd("playerctl play-pause"),
    { locked = true }
)

hl.bind(
    vars.mainMod .. " + XF86AudioNext",
    hl.dsp.exec_cmd("playerctl next"),
    { locked = true }
)

hl.bind(
    vars.mainMod .. " + XF86AudioPrev",
    hl.dsp.exec_cmd("playerctl previous"),
    { locked = true }
)

hl.bind(
    vars.mainMod .. " + XF86AudioStop",
    hl.dsp.exec_cmd("playerctl stop"),
    { locked = true }
)

hl.bind(
    vars.mainMod .. " + SHIFT + XF86AudioNext",
    hl.dsp.exec_cmd("playerctl position 10+"),
    { locked = true, repeating = true }
)

hl.bind(
    vars.mainMod .. " + SHIFT + XF86AudioPrev",
    hl.dsp.exec_cmd("playerctl position 10-"),
    { locked = true, repeating = true }
)



hl.bind(
    "XF86AudioNext",
    hl.dsp.exec_cmd("playerctl next"),
    { locked = true }
)

hl.bind(
    "XF86AudioPrev",
    hl.dsp.exec_cmd("playerctl previous"),
    { locked = true }
)

hl.bind(
    "SHIFT + XF86AudioNext",
    hl.dsp.exec_cmd("playerctl position 10+"),
    { locked = true, repeating = true }
)

hl.bind(
    "SHIFT + XF86AudioPrev",
    hl.dsp.exec_cmd("playerctl position 10-"),
    { locked = true, repeating = true }
)

hl.bind(
    "XF86AudioPause",
    hl.dsp.exec_cmd("playerctl play-pause"),
    { locked = true }
)

hl.bind(
    "XF86AudioPlay",
    hl.dsp.exec_cmd("playerctl play-pause"),
    { locked = true }
)





-- Profile switching is isolated in its own module so profile cycling,
-- power-profile synchronization, and profile application stay independent
-- from the live appearance tweak shortcuts below.
require("hypr_dots.profile_switcher")

-- ============================================================
-- LIVE APPEARANCE CONTROLS
-- Super + Shift + =/-              -> active + inactive opacity (2% per step)
-- Super + Ctrl + =/-               -> outer gaps (1 px per step, no upper limit)
-- Super + Ctrl + Shift + =/-       -> inner gaps (1 px per step, no upper limit)
-- Super + Alt + =/-                -> blur size (1 per step, no upper limit)
-- Super + Ctrl + Alt + =/-         -> window rounding (1 px per step, min 0)
-- Super + Alt + Shift + =/-      -> blur passes (1 per step, no upper limit)
-- Super + Alt + Shift + KP +/-    -> blur passes (numpad alternative)
-- ============================================================

local OPACITY_STEP = 0.02
local OPACITY_MIN = 0.20
local OPACITY_MAX = 1.00
local GAP_STEP = 1
-- Gaps can grow without an artificial upper cap; zero remains the floor.
local GAP_MIN = 0
local BLUR_SIZE_STEP = 1
-- Blur size/passes can grow without artificial upper caps; one is the floor.
local BLUR_SIZE_MIN = 1
local BLUR_PASSES_STEP = 1
local BLUR_PASSES_MIN = 1
local ROUNDING_STEP = 1
local ROUNDING_MIN = 0

local function read_config(path, fallback)
    local ok, value = pcall(hl.get_config, path)
    if not ok or value == nil then
        return fallback
    end
    return value
end

local function clamp(value, minimum, maximum)
    return math.max(minimum, math.min(maximum, value))
end

local function apply_runtime_config(config, error_label)
    local ok, err = pcall(hl.config, config)
    if not ok then
        appearance_notify(error_label .. ": " .. tostring(err), "err", 3000)
        return false
    end
    return true
end

local function update_opacity(direction)
    local active = tonumber(read_config("decoration.active_opacity", 1.0)) or 1.0
    local inactive = tonumber(read_config("decoration.inactive_opacity", 1.0)) or 1.0

    local next_active
    local next_inactive

    -- Full opacity is the one intentional exception: Normal and Performance
    -- start at 100/100. The first decrease establishes the standard 2-point
    -- active/inactive separation (98/96).
    if active >= OPACITY_MAX and inactive >= OPACITY_MAX then
        if direction < 0 then
            next_active = OPACITY_MAX - OPACITY_STEP
            next_inactive = OPACITY_MAX - (OPACITY_STEP * 2)
        else
            next_active = OPACITY_MAX
            next_inactive = OPACITY_MAX
        end
    else
        -- In every non-100/100 state, inactive is the reference value and
        -- active is always exactly 2 percentage points above it. This also
        -- repairs any old or manually-set pair that does not follow the rule.
        local inactive_min = OPACITY_MIN - OPACITY_STEP
        local inactive_max = direction > 0 and OPACITY_MAX or (OPACITY_MAX - OPACITY_STEP)
        next_inactive = clamp(inactive + (OPACITY_STEP * direction), inactive_min, inactive_max)
        next_active = math.min(OPACITY_MAX, next_inactive + OPACITY_STEP)
    end

    if not apply_runtime_config({
        decoration = {
            active_opacity = next_active,
            inactive_opacity = next_inactive,
        },
    }, "Opacity update failed") then
        return
    end

    appearance_notify(
        string.format(
            "Opacity  |  Active: %d%%  ·  Inactive: %d%%",
            math.floor(next_active * 100 + 0.5),
            math.floor(next_inactive * 100 + 0.5)
        ),
        "info",
        1400
    )
end

local function read_gap_sides(path)
    local value = read_config(path, nil)

    if type(value) == "number" then
        return {
            top = value,
            right = value,
            bottom = value,
            left = value,
        }
    end

    if type(value) == "table" then
        local top = tonumber(value.top) or 0
        return {
            top = top,
            right = tonumber(value.right) or top,
            bottom = tonumber(value.bottom) or top,
            left = tonumber(value.left) or top,
        }
    end

    -- A profile that omits a gap inherits the immutable appearance baseline
    -- (zero). The first increase therefore enables a visible gap at 1px.
    local fallback = 0
    return {
        top = fallback,
        right = fallback,
        bottom = fallback,
        left = fallback,
    }
end

local function format_gap_value(sides)
    if sides.top == sides.right
        and sides.top == sides.bottom
        and sides.top == sides.left then
        return tostring(sides.top) .. "px"
    end

    return string.format(
        "T:%d R:%d B:%d L:%dpx",
        sides.top,
        sides.right,
        sides.bottom,
        sides.left
    )
end

local function update_gap(config_key, direction, label)
    local path = "general." .. config_key
    local current = read_gap_sides(path)
    local next_sides = {
        top = math.max(GAP_MIN, current.top + (GAP_STEP * direction)),
        right = math.max(GAP_MIN, current.right + (GAP_STEP * direction)),
        bottom = math.max(GAP_MIN, current.bottom + (GAP_STEP * direction)),
        left = math.max(GAP_MIN, current.left + (GAP_STEP * direction)),
    }

    local uniform = next_sides.top == next_sides.right
        and next_sides.top == next_sides.bottom
        and next_sides.top == next_sides.left

    local next_value = uniform and next_sides.top or next_sides
    if not apply_runtime_config({
        general = {
            [config_key] = next_value,
        },
    }, label .. " update failed") then
        return
    end

    appearance_notify(label .. ": " .. format_gap_value(next_sides), "info", 1400)
end

local function update_blur_value(key, direction, label, step, minimum)
    local path = "decoration.blur." .. key
    local current = tonumber(read_config(path, minimum)) or minimum
    -- No upper cap: only keep the value at or above its valid minimum.
    local next_value = math.max(
        minimum,
        math.floor(current + (step * direction) + 0.5)
    )

    local was_enabled = read_config("decoration.blur.enabled", false) == true

    -- Runtime controls may temporarily enable an effect that is disabled in
    -- the selected preset. This only changes the live compositor config; the
    -- preset table remains untouched and is reapplied as its save point when
    -- the user switches away and later returns to this preset.
    if not apply_runtime_config({
        decoration = {
            blur = {
                enabled = true,
                [key] = next_value,
            },
        },
    }, label .. " update failed") then
        return
    end

    local message = label .. ": " .. tostring(next_value)
    if not was_enabled then
        message = message .. "  |  Blur enabled"
    end

    appearance_notify(message, "info", 1400)
end

local function update_blur_size(direction)
    update_blur_value(
        "size",
        direction,
        "Blur Size",
        BLUR_SIZE_STEP,
        BLUR_SIZE_MIN
    )
end

local function update_blur_passes(direction)
    update_blur_value(
        "passes",
        direction,
        "Blur Passes",
        BLUR_PASSES_STEP,
        BLUR_PASSES_MIN
    )
end

local function update_rounding(direction)
    local current = tonumber(read_config("decoration.rounding", 0)) or 0
    -- Keep zero as the floor; there is no artificial upper limit.
    local next_value = math.max(
        ROUNDING_MIN,
        math.floor(current + (ROUNDING_STEP * direction) + 0.5)
    )

    if not apply_runtime_config({
        decoration = {
            rounding = next_value,
        },
    }, "Window rounding update failed") then
        return
    end

    appearance_notify("Window rounding: " .. tostring(next_value) .. "px", "info", 1400)
end

-- Opacity: Shift is the requested modifier; EQUAL is the physical = key.
hl.bind(vars.mainMod .. " + SHIFT + EQUAL", function()
    update_opacity(1)
end, { repeating = true })

hl.bind(vars.mainMod .. " + SHIFT + MINUS", function()
    update_opacity(-1)
end, { repeating = true })

-- Blur size: Super + Alt + EQUAL/MINUS (physical =/- keys).
hl.bind(vars.mainMod .. " + ALT + EQUAL", function()
    update_blur_size(1)
end, { repeating = true })

hl.bind(vars.mainMod .. " + ALT + MINUS", function()
    update_blur_size(-1)
end, { repeating = true })

-- Window rounding: Super + Ctrl + Alt + EQUAL/MINUS.
hl.bind(vars.mainMod .. " + CTRL + ALT + EQUAL", function()
    update_rounding(1)
end, { repeating = true })

hl.bind(vars.mainMod .. " + CTRL + ALT + MINUS", function()
    update_rounding(-1)
end, { repeating = true })

-- Blur passes: Super + Alt + Shift + EQUAL/MINUS.
hl.bind(vars.mainMod .. " + ALT + SHIFT + EQUAL", function()
    update_blur_passes(1)
end, { repeating = true })

hl.bind(vars.mainMod .. " + ALT + SHIFT + MINUS", function()
    update_blur_passes(-1)
end, { repeating = true })

-- Numpad aliases use the same modifiers.
hl.bind(vars.mainMod .. " + ALT + SHIFT + KP_ADD", function()
    update_blur_passes(1)
end, { repeating = true })

hl.bind(vars.mainMod .. " + ALT + SHIFT + KP_SUBTRACT", function()
    update_blur_passes(-1)
end, { repeating = true })

-- Outer gaps: CTRL + EQUAL/MINUS (physical =/- keys).
-- KP_ADD/KP_SUBTRACT remain available as numpad aliases.
hl.bind(vars.mainMod .. " + CTRL + KP_ADD", function()
    update_gap("gaps_out", 1, "Outer gap")
end, { repeating = true })

hl.bind(vars.mainMod .. " + CTRL + KP_SUBTRACT", function()
    update_gap("gaps_out", -1, "Outer gap")
end, { repeating = true })

hl.bind(vars.mainMod .. " + CTRL + EQUAL", function()
    update_gap("gaps_out", 1, "Outer gap")
end, { repeating = true })

hl.bind(vars.mainMod .. " + CTRL + MINUS", function()
    update_gap("gaps_out", -1, "Outer gap")
end, { repeating = true })

-- Inner gaps: add the explicitly requested Shift modifier to CTRL + =/-.
-- Shifted numpad +/- aliases are also available.
hl.bind(vars.mainMod .. " + CTRL + SHIFT + KP_ADD", function()
    update_gap("gaps_in", 1, "Inner gap")
end, { repeating = true })

hl.bind(vars.mainMod .. " + CTRL + SHIFT + KP_SUBTRACT", function()
    update_gap("gaps_in", -1, "Inner gap")
end, { repeating = true })

hl.bind(vars.mainMod .. " + CTRL + SHIFT + EQUAL", function()
    update_gap("gaps_in", 1, "Inner gap")
end, { repeating = true })

hl.bind(vars.mainMod .. " + CTRL + SHIFT + MINUS", function()
    update_gap("gaps_in", -1, "Inner gap")
end, { repeating = true })

