
local vars = require("hypr_dots.variables")
local notifications = require("hypr_dots.notifications")
local register_bind = require("hypr_dots.shortcut_keys").register

local bind_other = register_bind
local bind_appearance = register_bind

local appearance_profiles = require("hypr_dots.appearance")
local profile_switcher = require("hypr_dots.profile_switcher")
local appearance_names = appearance_profiles.names()
local default_appearance_name = "normal"
if not appearance_profiles.get_config(default_appearance_name) then
    default_appearance_name = appearance_names[1]
end
local default_appearance = default_appearance_name
    and select(1, appearance_profiles.get_config(default_appearance_name)) or {}

-- Resolve numeric fallback values from a complete built-in appearance schema.
-- Normal is preferred, but removing that theme file does not break controls.
-- This avoids jumping to a control's minimum when Hyprland has not exposed a
-- live value yet (notably when tuning a blur variant for the first time).
local function get_schema_default(path)
    local value = default_appearance
    for part in tostring(path):gmatch("[^.]+") do
        if type(value) ~= "table" then
            return nil
        end
        value = value[part]
    end
    return value
end

-- All compositor-facing modules use one notification style.
local function appearance_notify(message, icon, timeout)
    notifications.show(message, icon or "info", timeout or 1800)
end



-- Helper for MainMod-based brightness shortcuts.
local function bind_brightness(key, adjustment)
    bind_other(
        key,
        hl.dsp.exec_cmd("brightnessctl set " .. adjustment),
        { locked = true, repeating = true }
    )
end

-- Function-row controls are available through MainMod + F1..F12 only.


bind_other(
    vars.mainMod .. " + F1",
    hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"),
    { locked = true }
)

bind_other(
    vars.mainMod .. " + F2",
    hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 1%-"),
    { locked = true, repeating = true }
)

bind_other(
    vars.mainMod .. " + SHIFT + F2",
    hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SOURCE@ 1%-"),
    { locked = true, repeating = true }
)

bind_other(
    vars.mainMod .. " + F3",
    hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 1%+"),
    { locked = true, repeating = true }
)

bind_other(
    vars.mainMod .. " + SHIFT + F3",
    hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SOURCE@ 1%+"),
    { locked = true, repeating = true }
)

bind_other(
    vars.mainMod .. " + F4",
    hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"),
    { locked = true, repeating = true }
)

-- Super + function-row shortcuts mirror the physical Fn hotkey actions.
bind_other(
    vars.mainMod .. " + F5",
    hl.dsp.exec_cmd(vars.lock_screen),
    { locked = true }
)

bind_brightness(vars.mainMod .. " + F6", "1%-")
bind_brightness(vars.mainMod .. " + F7", "1%+")

bind_other(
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
bind_other(
    vars.mainMod .. " + F9",
    hl.dsp.exec_cmd("playerctl play-pause"),
    { locked = true }
)

bind_other(
    vars.mainMod .. " + F10",
    hl.dsp.exec_cmd("playerctl previous"),
    { locked = true }
)

bind_other(
    vars.mainMod .. " + F11",
    hl.dsp.exec_cmd("playerctl next"),
    { locked = true }
)

bind_other(
    vars.mainMod .. " + F12",
    hl.dsp.exec_cmd("playerctl stop"),
    { locked = true }
)

bind_other(
    vars.mainMod .. " + SHIFT + F10",
    hl.dsp.exec_cmd("playerctl position 5-"),
    { locked = true, repeating = true }
)

bind_other(
    vars.mainMod .. " + SHIFT + F11",
    hl.dsp.exec_cmd("playerctl position 5+"),
    { locked = true, repeating = true }
)

-- Physical multimedia keys (Fn layer). These intentionally duplicate the
-- MainMod + F9..F12 controls so the laptop's dedicated media keys keep working.
bind_other(
    "XF86AudioPlay",
    hl.dsp.exec_cmd("playerctl play-pause"),
    { locked = true }
)

bind_other(
    "XF86AudioPause",
    hl.dsp.exec_cmd("playerctl play-pause"),
    { locked = true }
)

bind_other(
    "XF86AudioNext",
    hl.dsp.exec_cmd("playerctl next"),
    { locked = true }
)

bind_other(
    "XF86AudioPrev",
    hl.dsp.exec_cmd("playerctl previous"),
    { locked = true }
)

bind_other(
    "XF86AudioStop",
    hl.dsp.exec_cmd("playerctl stop"),
    { locked = true }
)

-- Fn + Shift + Next/Previous seek forward/backward by 10 seconds.
bind_other(
    "SHIFT + XF86AudioNext",
    hl.dsp.exec_cmd("playerctl position 5+"),
    { locked = true, repeating = true }
)

bind_other(
    "SHIFT + XF86AudioPrev",
    hl.dsp.exec_cmd("playerctl position 5-"),
    { locked = true, repeating = true }
)


-- Custom snapshot handling remains separate from the live appearance
-- controls. The profile switcher is loaded above so the power-save lock can
-- guard every appearance mutation at the shared config-apply boundary.
require("hypr_dots.custom_profiles")

-- ============================================================
-- LIVE APPEARANCE CONTROLS
--
-- Modifier groups:
--   MainMod + Shift           -> Opacity (legacy) plus blur variant/tuning keys
--   MainMod + Shift + Ctrl    -> Fine blur controls, flags and proportional blend
--   MainMod + Shift + Alt     -> Blur passes, active-variant tuning and blur colors
--   MainMod + Alt             -> Blur size (legacy), fullscreen opacity and visual effects
--   MainMod + Ctrl            -> Window geometry (gaps, rounding and border thickness)
--   MainMod + Ctrl + Alt      -> Advanced geometry and groupbar layout
--   MainMod + Alt + Shift     -> Blur-pass/variant tuning and glow controls
--   MainMod + Ctrl+Alt+Shift  -> No-group border colors and advanced effects
--
-- Physical key layout:
--   = / -       increase / decrease
--   [ / ]       left / right or previous / next
--   ; / '       decrease / increase
--   , / .       decrease / increase
-- ============================================================

local OPACITY_STEP = 0.02
local OPACITY_MIN = 0.18
local OPACITY_MAX = 1.00
local GAP_STEP = 1
local GAP_MIN = 0
local GAP_MAX = math.huge
local BORDER_SIZE_MIN = 0
local BORDER_SIZE_MAX = 20
local ROUNDING_MIN = 0
local ROUNDING_MAX = math.huge
local ROUNDING_POWER_MIN = 1.0
local ROUNDING_POWER_MAX = 10.0
local BLUR_VARIANTS = {
    "kawase",
    "acrylic",
    "aurora",
    "drops",
    "fluid_jar",
    "frost",
    "haze",
    "heat_shimmer",
    "prism",
    "ripple",
    "water",
}

local VARIANT_TUNERS = {
    kawase = {
        controls = {
            { path = "decoration.blur.brightness", label = "Brightness", step = 0.05, min = 0.0, max = 2.0, decimals = 2 },
            { path = "decoration.blur.noise", label = "Noise", step = 0.01, min = 0.0, max = 1.0, decimals = 2 },
            { path = "decoration.blur.contrast", label = "Contrast", step = 0.05, min = 0.0, max = 2.0, decimals = 2 },
        },
    },
    acrylic = {
        controls = {
            { path = "decoration.blur.acrylic.refraction", label = "Acrylic refraction", step = 1, min = 0, max = 48, decimals = 0 },
            { path = "decoration.blur.acrylic.clarity", label = "Acrylic clarity", step = 0.05, min = 0.0, max = 1.0, decimals = 2 },
            { path = "decoration.blur.acrylic.aberration", label = "Acrylic aberration", step = 0.005, min = 0.0, max = 0.25, decimals = 3 },
            { path = "decoration.blur.acrylic.bulb", label = "Acrylic edge width", step = 4, min = 4, max = 256, decimals = 0 },
        },
        colors = {
            primary = "decoration.blur.acrylic.tint",
        },
    },
    aurora = {
        controls = {
            { path = "decoration.blur.aurora.intensity", label = "Aurora intensity", step = 0.05, min = 0.0, max = 1.0, decimals = 2 },
            { path = "decoration.blur.aurora.speed", label = "Aurora speed", step = 0.25, min = 0.0, max = 10.0, decimals = 2 },
            { path = "decoration.blur.glass.refraction", label = "Glass refraction", step = 1, min = 0.0, max = 20.0, decimals = 0 },
            { path = "decoration.blur.glass.roughness", label = "Glass roughness", step = 0.05, min = 0.0, max = 1.0, decimals = 2 },
            { path = "decoration.blur.glass.size", label = "Glass pattern size", step = 4, min = 4.0, max = 512.0, decimals = 0 },
        },
        colors = {
            primary = "decoration.blur.aurora.color1",
            secondary = "decoration.blur.aurora.color2",
        },
    },
    drops = {
        controls = {
            { path = "decoration.blur.drops.speed", label = "Drops speed", step = 0.25, min = 0.0, max = 10.0, decimals = 2 },
            { path = "decoration.blur.glass.refraction", label = "Glass refraction", step = 1, min = 0.0, max = 20.0, decimals = 0 },
            { path = "decoration.blur.glass.roughness", label = "Glass roughness", step = 0.05, min = 0.0, max = 1.0, decimals = 2 },
            { path = "decoration.blur.glass.size", label = "Glass pattern size", step = 4, min = 4.0, max = 512.0, decimals = 0 },
        },
    },
    fluid_jar = {
        controls = {
            { path = "decoration.blur.fluid_jar.distortion", label = "Fluid distortion", step = 0.25, min = 0.0, max = 10.0, decimals = 2 },
            { path = "decoration.blur.fluid_jar.fill_amount", label = "Fluid fill", step = 0.05, min = 0.0, max = 1.0, decimals = 2 },
            { path = "decoration.blur.fluid_jar.mass", label = "Fluid mass", step = 0.1, min = 0.1, max = 10.0, decimals = 2 },
            { path = "decoration.blur.fluid_jar.precision", label = "Fluid precision", step = 0.25, min = 0.5, max = 8.0, decimals = 2 },
            { path = "decoration.blur.fluid_jar.speed", label = "Fluid speed", step = 0.25, min = 0.0, max = 10.0, decimals = 2 },
            { path = "decoration.blur.fluid_jar.turbulence", label = "Fluid turbulence", step = 0.1, min = 0.0, max = 5.0, decimals = 2 },
        },
        colors = {
            primary = "decoration.blur.fluid_jar.color",
        },
    },
    frost = {
        controls = {
            { path = "decoration.blur.contrast", label = "Frost contrast", step = 0.05, min = 0.0, max = 2.0, decimals = 2 },
            { path = "decoration.blur.brightness", label = "Frost brightness", step = 0.05, min = 0.0, max = 2.0, decimals = 2 },
            { path = "decoration.blur.noise", label = "Frost noise", step = 0.01, min = 0.0, max = 1.0, decimals = 2 },
        },
    },
    haze = {
        controls = {
            { path = "decoration.blur.haze.intensity", label = "Haze intensity", step = 0.05, min = 0.0, max = 1.0, decimals = 2 },
            { path = "decoration.blur.haze.iridescence", label = "Haze iridescence", step = 0.05, min = 0.0, max = 1.0, decimals = 2 },
            { path = "decoration.blur.brightness", label = "Haze brightness", step = 0.05, min = 0.0, max = 2.0, decimals = 2 },
        },
    },
    heat_shimmer = {
        controls = {
            { path = "decoration.blur.heat_shimmer.speed", label = "Shimmer speed", step = 0.25, min = 0.0, max = 10.0, decimals = 2 },
            { path = "decoration.blur.glass.refraction", label = "Glass refraction", step = 1, min = 0.0, max = 20.0, decimals = 0 },
            { path = "decoration.blur.glass.roughness", label = "Glass roughness", step = 0.05, min = 0.0, max = 1.0, decimals = 2 },
            { path = "decoration.blur.glass.size", label = "Glass pattern size", step = 4, min = 4.0, max = 512.0, decimals = 0 },
        },
    },
    prism = {
        controls = {
            { path = "decoration.blur.glass.refraction", label = "Prism refraction", step = 1, min = 0.0, max = 20.0, decimals = 0 },
            { path = "decoration.blur.glass.roughness", label = "Prism roughness", step = 0.05, min = 0.0, max = 1.0, decimals = 2 },
            { path = "decoration.blur.glass.size", label = "Prism pattern size", step = 4, min = 4.0, max = 512.0, decimals = 0 },
        },
    },
    ripple = {
        controls = {
            { path = "decoration.blur.ripple.strength", label = "Ripple strength", step = 1, min = 0.0, max = 32.0, decimals = 0 },
            { path = "decoration.blur.ripple.width", label = "Ripple width", step = 1, min = 1.0, max = 200.0, decimals = 0 },
            { path = "decoration.blur.ripple.duration", label = "Ripple duration", step = 0.05, min = 0.05, max = 5.0, decimals = 2 },
            { path = "decoration.blur.ripple.radius", label = "Ripple radius", step = 10, min = 1.0, max = 1000.0, decimals = 0 },
        },
    },
    water = {
        controls = {
            { path = "decoration.blur.water.strength", label = "Water strength", step = 1, min = 0.0, max = 32.0, decimals = 0 },
            { path = "decoration.blur.water.damping", label = "Water damping", step = 0.05, min = 0.0, max = 1.0, decimals = 2 },
            { path = "decoration.blur.water.speed", label = "Water speed", step = 0.25, min = 0.0, max = 10.0, decimals = 2 },
            { path = "decoration.blur.water.duration", label = "Water duration", step = 0.5, min = 0.5, max = 60.0, decimals = 1 },
            { path = "decoration.blur.water.radius", label = "Water radius", step = 5, min = 1.0, max = 1000.0, decimals = 0 },
        },
    },
}

local VARIANT_TUNING_KEYS = {
    { decrease = "BRACKETLEFT", increase = "BRACKETRIGHT" },
    { decrease = "SEMICOLON", increase = "APOSTROPHE" },
    { decrease = "COMMA", increase = "PERIOD" },
    { decrease = "KP_1", increase = "KP_2" },
    { decrease = "KP_3", increase = "KP_4" },
    { decrease = "KP_5", increase = "KP_6" },
}

local BLUR_COLOR_PALETTES = {
    acrylic = {
        primary = {
            { name = "Aqua", value = 0x14EEF5FF },
            { name = "Violet", value = 0x147A4DFF },
            { name = "Rose", value = 0x14FF5CA8 },
            { name = "Mint", value = 0x1455DDAA },
            { name = "Amber", value = 0x14FFB454 },
        },
    },
    aurora = {
        primary = {
            { name = "Aqua", value = 0x29F0A0FF },
            { name = "Violet", value = 0x7A4DFFFF },
            { name = "Rose", value = 0xFF5CA8FF },
            { name = "Mint", value = 0x55DDAAFF },
        },
        secondary = {
            { name = "Violet", value = 0x7A4DFFFF },
            { name = "Blue", value = 0x386BFFFF },
            { name = "Rose", value = 0xFF5CA8FF },
            { name = "Amber", value = 0xFFB454FF },
        },
    },
    fluid_jar = {
        primary = {
            { name = "Magenta", value = 0xCC3399FF },
            { name = "Aqua", value = 0x33C9CCFF },
            { name = "Violet", value = 0x7744DDFF },
            { name = "Amber", value = 0xDD8833FF },
            { name = "Mint", value = 0x33BB88FF },
        },
    },
}

local last_config_read_errors = {}

local function read_config(path, fallback)
    local ok, value = pcall(hl.get_config, path)
    if not ok then
        local detail = tostring(value)
        if last_config_read_errors[path] ~= detail then
            last_config_read_errors[path] = detail
            appearance_notify("Could not read " .. path .. ": " .. detail, "err", 3000)
        end
        return nil, false
    end

    last_config_read_errors[path] = nil
    if value == nil then return fallback, true end
    return value, true
end

local BLUR_VARIANT_SET = {}
for _, variant in ipairs(BLUR_VARIANTS) do
    BLUR_VARIANT_SET[variant] = true
end

local cached_blur_variant
local cached_blur_profile

local function get_profile_blur_variant(profile_name)
    if type(profile_name) ~= "string" then return nil end
    local profile_config = appearance_profiles.get_config(profile_name)
    if type(profile_config) ~= "table"
        or type(profile_config.decoration) ~= "table"
        or type(profile_config.decoration.blur) ~= "table" then
        return nil
    end
    local variant = profile_config.decoration.blur.variant
    if type(variant) == "string" and BLUR_VARIANT_SET[variant] then
        return variant
    end
    return nil
end

local function read_blur_variant()
    local value, read_ok = read_config("decoration.blur.variant", "kawase")
    if not read_ok then return nil, false end

    local profile_name = profile_switcher.current_appearance_profile()
    if type(value) == "string" then
        if BLUR_VARIANT_SET[value] then
            cached_blur_variant = value
            cached_blur_profile = profile_name
        end
        return value, true
    end

    -- Some 0.57 builds expose this string enum as a number through
    -- hl.get_config(). Do not stringify/guess that number: use the selected
    -- theme's declared variant, or our last successful runtime selection.
    if cached_blur_profile ~= profile_name or not cached_blur_variant then
        cached_blur_variant = get_profile_blur_variant(profile_name)
            or get_schema_default("decoration.blur.variant")
            or "kawase"
        cached_blur_profile = profile_name
    end

    if type(cached_blur_variant) == "string" and BLUR_VARIANT_SET[cached_blur_variant] then
        return cached_blur_variant, true
    end
    return nil, false
end

local function remember_blur_variant(variant)
    if type(variant) == "string" and BLUR_VARIANT_SET[variant] then
        cached_blur_variant = variant
        cached_blur_profile = profile_switcher.current_appearance_profile()
    end
end

local function finite_number(value)
    local number = tonumber(value)
    if not number or number ~= number or number == math.huge or number == -math.huge then
        return nil
    end
    return number
end

local function clamp(value, minimum, maximum)
    return math.max(minimum, math.min(maximum, value))
end

local function read_color_number(path, fallback)
    local raw_value, read_ok = read_config(path, fallback)
    if not read_ok then return nil, false end
    local value = finite_number(raw_value)
    if value == nil then
        appearance_notify("Could not read " .. path .. ": invalid color value", "err", 3000)
        return nil, false
    end
    return value, true
end

local function round_to(value, decimals)
    decimals = decimals or 0

    -- Hyprland's runtime config API expects integer-typed values for integer
    -- options (for example decoration.blur.size and decoration.rounding).
    -- Dividing by 1 turns an otherwise whole Lua number into a float in Lua
    -- 5.3/5.4, which triggers errors such as "integer or bool needed".
    if decimals <= 0 then
        return math.floor(value + 0.5)
    end

    local factor = 10 ^ decimals
    return math.floor((value * factor) + 0.5) / factor
end

local function format_number(value, decimals)
    if decimals and decimals > 0 then
        return string.format("%." .. decimals .. "f", value)
    end
    return tostring(math.floor(value + 0.5))
end

local function patch_for_path(path, value)
    local parts = {}
    for part in tostring(path):gmatch("[^.]+") do
        parts[#parts + 1] = part
    end
    assert(#parts > 0, "A config path is required")

    local patch = {}
    local node = patch
    for index = 1, #parts - 1 do
        node[parts[index]] = {}
        node = node[parts[index]]
    end
    node[parts[#parts]] = value
    return patch
end

local function apply_runtime_config(config, error_label)
    if profile_switcher.is_appearance_locked() then
        profile_switcher.notify_appearance_locked()
        return false
    end

    local ok, result = pcall(hl.config, config)
    if not ok or result == false then
        local detail = ok and "Hyprland rejected the runtime configuration" or result
        appearance_notify(error_label .. ": " .. tostring(detail), "err", 3200)
        return false
    end
    return true
end

local function set_config_value(path, value, label, options)
    options = options or {}
    local patch = patch_for_path(path, value)

    if options.enable_blur then
        patch.decoration = patch.decoration or {}
        patch.decoration.blur = patch.decoration.blur or {}
        patch.decoration.blur.enabled = true
    end
    if options.enable_wobble then
        patch.decoration = patch.decoration or {}
        patch.decoration.wobble = patch.decoration.wobble or {}
        patch.decoration.wobble.enabled = true
    end
    if options.enable_motion_blur then
        patch.decoration = patch.decoration or {}
        patch.decoration.motion_blur = patch.decoration.motion_blur or {}
        patch.decoration.motion_blur.enabled = true
    end
    if options.enable_glow then
        patch.decoration = patch.decoration or {}
        patch.decoration.glow = patch.decoration.glow or {}
        patch.decoration.glow.enabled = true
    end
    if options.enable_dim then
        patch.decoration = patch.decoration or {}
        patch.decoration.dim_inactive = true
    end

    if not apply_runtime_config(patch, label .. " update failed") then
        return false
    end
    return true
end

local function update_number(path, direction, label, step, minimum, maximum, decimals, options)
    options = options or {}
    local default_value = options.default
    if default_value == nil then
        default_value = get_schema_default(path)
    end
    if default_value == nil then
        default_value = minimum
    end

    local raw_value, read_ok = read_config(path, default_value)
    if not read_ok then return false end
    local current = finite_number(raw_value)
    if current == nil then
        appearance_notify("Could not update " .. path .. ": Hyprland returned a non-finite or non-numeric value",
            "err", 3000)
        return false
    end
    current = clamp(current, minimum, maximum)

    -- Round first, then clamp. Rounding after clamping can cross a bound
    -- (for example 0.0001 becoming 0.0) and write an invalid value.
    local next_value = clamp(
        round_to(current + (step * direction), decimals or 0),
        minimum,
        maximum
    )

    if not set_config_value(path, next_value, label, options) then
        return
    end

    local message = label .. ": " .. format_number(next_value, decimals)
    if next_value == current then
        message = message .. "  ·  limit reached"
    elseif options.suffix then
        message = message .. options.suffix
    end
    if options.note then
        message = message .. "  ·  " .. options.note
    end
    appearance_notify(message, "info", 1500)
end

local function toggle_value(path, label, options)
    options = options or {}
    local raw_value, read_ok = read_config(path, options.default or false)
    if not read_ok then return false end
    if type(raw_value) ~= "boolean" then
        appearance_notify("Could not toggle " .. path .. ": Hyprland returned a non-boolean value",
            "err", 3000)
        return false
    end
    local current = raw_value
    local next_value = not current
    local patch = patch_for_path(path, next_value)

    if options.enable_blur then
        patch.decoration.blur.enabled = true
    end
    if options.enable_dim then
        patch.decoration.dim_inactive = true
    end
    if path == "decoration.blur.new_optimizations" and not next_value then
        patch.decoration.blur.xray = false
    elseif path == "decoration.blur.xray" and next_value then
        local optimizations_enabled, optimization_read_ok = read_config(
            "decoration.blur.new_optimizations", true
        )
        if not optimization_read_ok then return false end
        if type(optimizations_enabled) ~= "boolean" then
            appearance_notify("Could not enable X-Ray: invalid new-optimizations state", "err", 3000)
            return false
        end
        if not optimizations_enabled then
            patch.decoration.blur.new_optimizations = true
        end
    elseif path == "decoration.blur.proportional" and next_value then
        -- Hyprland requires shader blur blending for proportional blur.
        -- Do not turn this shared renderer option off again when proportional
        -- blur is disabled; another feature or user setting may rely on it.
        patch.render = patch.render or {}
        patch.render.use_shader_blur_blend = true
    end

    if not apply_runtime_config(patch, label .. " toggle failed") then
        return
    end

    local state = next_value and "On" or "Off"
    local note = options.note or ""
    if path == "decoration.blur.xray" and next_value then
        note = "new optimizations enabled"
    elseif path == "decoration.blur.new_optimizations" and not next_value then
        note = "X-Ray disabled"
    elseif path == "decoration.blur.proportional" and next_value then
        note = "shader blur blending enabled"
    elseif path == "decoration.blur.proportional" and not next_value then
        note = "shader blur blending left unchanged"
    end
    appearance_notify(label .. ": " .. state .. (note ~= "" and ("  ·  " .. note) or ""), "info", 1600)
end

local function update_opacity(direction)
    local active_value, active_read_ok = read_config("decoration.active_opacity", 1.0)
    if not active_read_ok then return false end
    local inactive_value, inactive_read_ok = read_config("decoration.inactive_opacity", 1.0)
    if not inactive_read_ok then return false end
    local active = finite_number(active_value)
    local inactive = finite_number(inactive_value)
    if active == nil or inactive == nil then
        appearance_notify("Could not update opacity: Hyprland returned a non-finite or non-numeric value",
            "err", 3000)
        return false
    end
    active = clamp(active, OPACITY_MIN, OPACITY_MAX)
    inactive = clamp(inactive, OPACITY_MIN, OPACITY_MAX)

    local next_inactive
    local next_active
    if active >= OPACITY_MAX and inactive >= OPACITY_MAX and direction < 0 then
        next_active = OPACITY_MAX - OPACITY_STEP
        next_inactive = OPACITY_MAX - (OPACITY_STEP * 2)
    else
        next_inactive = clamp(inactive + (OPACITY_STEP * direction), OPACITY_MIN, OPACITY_MAX)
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

    appearance_notify(string.format(
        "Opacity  ·  Active %d%%  /  Inactive %d%%",
        math.floor(next_active * 100 + 0.5),
        math.floor(next_inactive * 100 + 0.5)
    ), "info", 1500)
end

local function read_gap_sides(path)
    local value, read_ok = read_config(path, get_schema_default(path))
    if not read_ok then return nil, false end
    if type(value) == "number" or type(value) == "string" then
        local uniform = finite_number(value)
        if uniform == nil then
            appearance_notify("Could not read " .. path .. ": invalid gap value", "err", 3000)
            return nil, false
        end
        return { top = uniform, right = uniform, bottom = uniform, left = uniform }, true
    end
    if type(value) == "table" then
        local top = value.top == nil and 0 or finite_number(value.top)
        if top == nil then
            appearance_notify("Could not read " .. path .. ": invalid top gap", "err", 3000)
            return nil, false
        end
        local sides = { top = top }
        for _, side in ipairs({ "right", "bottom", "left" }) do
            local side_value = value[side] == nil and top or finite_number(value[side])
            if side_value == nil then
                appearance_notify("Could not read " .. path .. ": invalid " .. side .. " gap", "err", 3000)
                return nil, false
            end
            sides[side] = side_value
        end
        return sides, true
    end
    appearance_notify("Could not read " .. path .. ": unsupported gap value", "err", 3000)
    return nil, false
end

local function format_gap_value(sides)
    if sides.top == sides.right and sides.top == sides.bottom and sides.top == sides.left then
        return tostring(sides.top) .. "px"
    end
    return string.format("T:%g R:%g B:%g L:%gpx", sides.top, sides.right, sides.bottom, sides.left)
end

local function update_gap(config_key, direction, label)
    local path = "general." .. config_key
    local current, read_ok = read_gap_sides(path)
    if not read_ok or not current then return false end
    local next_sides = {
        top = clamp(current.top + (GAP_STEP * direction), GAP_MIN, GAP_MAX),
        right = clamp(current.right + (GAP_STEP * direction), GAP_MIN, GAP_MAX),
        bottom = clamp(current.bottom + (GAP_STEP * direction), GAP_MIN, GAP_MAX),
        left = clamp(current.left + (GAP_STEP * direction), GAP_MIN, GAP_MAX),
    }
    local uniform = next_sides.top == next_sides.right
        and next_sides.top == next_sides.bottom
        and next_sides.top == next_sides.left
    local next_value = uniform and next_sides.top or next_sides

    if not apply_runtime_config({ general = { [config_key] = next_value } }, label .. " update failed") then
        return
    end
    appearance_notify(label .. ": " .. format_gap_value(next_sides), "info", 1400)
end

local function cycle_blur_variant(direction)
    local current, read_ok = read_blur_variant()
    if not read_ok or not current then
        appearance_notify("Could not cycle blur variant: active variant is unavailable", "err", 3000)
        return false
    end
    local current_index
    for index, variant in ipairs(BLUR_VARIANTS) do
        if variant == current then
            current_index = index
            break
        end
    end
    if not current_index then
        appearance_notify("Unsupported blur variant: " .. current, "warn", 2200)
        return false
    end
    local next_index = ((current_index - 1 + direction) % #BLUR_VARIANTS) + 1
    local next_variant = BLUR_VARIANTS[next_index]

    if not apply_runtime_config({
        decoration = { blur = { enabled = true, variant = next_variant } },
    }, "Blur variant update failed") then
        return
    end
    remember_blur_variant(next_variant)

    appearance_notify(
        "Blur variant: " .. next_variant .. "  ·  variants can increase GPU/CPU usage",
        next_variant == "fluid_jar" and "warn" or "info",
        2200
    )
end

local function tune_active_blur_variant(index, direction)
    local variant, read_ok = read_blur_variant()
    if not read_ok or not variant then return false end
    local variant_controls = VARIANT_TUNERS[variant]
    if not variant_controls then
        appearance_notify("Unsupported blur variant: " .. variant, "warn", 1800)
        return
    end
    local control = variant_controls.controls[index]
    if not control then
        appearance_notify("No tuning option " .. index .. " for blur variant: " .. variant, "warn", 1800)
        return
    end

    update_number(
        control.path,
        direction,
        control.label,
        control.step,
        control.min,
        control.max,
        control.decimals,
        { enable_blur = true, note = variant }
    )
end

local function cycle_blur_color(which, direction)
    local variant, read_ok = read_blur_variant()
    if not read_ok or not variant then return false end
    local variant_colors = BLUR_COLOR_PALETTES[variant]
    local palette = variant_colors and variant_colors[which]
    local variant_data = VARIANT_TUNERS[variant]
    local path = variant_data and variant_data.colors and variant_data.colors[which]

    if not palette or not path then
        appearance_notify("No " .. which .. " color control for blur variant: " .. variant, "warn", 1800)
        return
    end

    local current, read_ok = read_color_number(path, palette[1].value)
    if not read_ok then return false end
    local current_index
    for index, color in ipairs(palette) do
        if color.value == current then
            current_index = index
            break
        end
    end

    if not current_index then
        current_index = direction > 0 and 0 or 1
    end
    local next_index = ((current_index - 1 + direction) % #palette) + 1
    local selected = palette[next_index]
    if not set_config_value(path, selected.value, "Blur color", { enable_blur = true }) then
        return
    end
    appearance_notify(variant .. " " .. which .. " color: " .. selected.name, "info", 1600)
end

local function cycle_glow_color(which, direction)
    local palette = {
        { name = "Ice", value = 0x30C8FFFF },
        { name = "Violet", value = 0x9366FFFF },
        { name = "Rose", value = 0xFF5CA8FF },
        { name = "Mint", value = 0x55DDAAFF },
        { name = "White", value = 0xE8F0FFFF },
    }
    local field = which == "inactive" and "color_inactive" or "color"
    local path = "decoration.glow." .. field
    local current, read_ok = read_color_number(path, get_schema_default(path) or palette[1].value)
    if not read_ok then return false end
    local current_index
    for index, color in ipairs(palette) do
        if color.value == current then
            current_index = index
            break
        end
    end
    if not current_index then
        current_index = direction > 0 and 0 or 1
    end
    local next_index = ((current_index - 1 + direction) % #palette) + 1
    local selected = palette[next_index]

    if not apply_runtime_config({
        decoration = { glow = { enabled = true, [field] = selected.value } },
    }, "Glow color update failed") then
        return
    end
    local label = which == "inactive" and "Inactive window glow" or "Active window glow"
    appearance_notify(label .. " color: " .. selected.name, "info", 1500)
end

local function cycle_appearance_color(path, label, palette, direction)
    local current, read_ok = read_color_number(path, palette[1].value)
    if not read_ok then return false end
    local current_index
    for index, color in ipairs(palette) do
        if color.value == current then
            current_index = index
            break
        end
    end
    if not current_index then
        current_index = direction > 0 and 0 or 1
    end

    local selected = palette[((current_index - 1 + direction) % #palette) + 1]
    if not apply_runtime_config(patch_for_path(path, selected.value), label .. " update failed") then
        return
    end
    appearance_notify(label .. ": " .. selected.name, "info", 1600)
end

local FONT_WEIGHTS = {
    "thin",
    "ultralight",
    "light",
    "semilight",
    "book",
    "normal",
    "medium",
    "semibold",
    "bold",
    "ultrabold",
    "heavy",
    "ultraheavy",
}

local NUMERIC_FONT_WEIGHTS = { 100, 200, 300, 350, 400, 500, 600, 700, 800, 900, 1000 }

local function cycle_font_weight(path, label, direction)
    local current_value, read_ok = read_config(path, "normal")
    if not read_ok then return false end

    local selected
    if type(current_value) == "number" then
        if not appearance_profiles.is_valid_font_weight(current_value) then
            appearance_notify(label .. " returned an invalid numeric font weight", "warn", 2200)
            return false
        end

        local current_index
        for index, weight in ipairs(NUMERIC_FONT_WEIGHTS) do
            if weight == current_value then
                current_index = index
                break
            end
        end

        if current_index then
            selected = NUMERIC_FONT_WEIGHTS[((current_index - 1 + direction) % #NUMERIC_FONT_WEIGHTS) + 1]
        elseif direction >= 0 then
            for _, weight in ipairs(NUMERIC_FONT_WEIGHTS) do
                if weight > current_value then selected = weight; break end
            end
            selected = selected or NUMERIC_FONT_WEIGHTS[1]
        else
            for index = #NUMERIC_FONT_WEIGHTS, 1, -1 do
                if NUMERIC_FONT_WEIGHTS[index] < current_value then selected = NUMERIC_FONT_WEIGHTS[index]; break end
            end
            selected = selected or NUMERIC_FONT_WEIGHTS[#NUMERIC_FONT_WEIGHTS]
        end
    elseif type(current_value) == "string" then
        local current_index
        for index, weight in ipairs(FONT_WEIGHTS) do
            if weight == current_value then current_index = index; break end
        end
        if not current_index then
            appearance_notify(label .. ": unsupported font-weight value '" .. current_value .. "'", "warn", 2200)
            return false
        end
        selected = FONT_WEIGHTS[((current_index - 1 + direction) % #FONT_WEIGHTS) + 1]
    else
        appearance_notify(label .. " is not a valid font-weight value", "warn", 2200)
        return false
    end

    if not appearance_profiles.is_valid_font_weight(selected) then
        appearance_notify(label .. " produced an invalid font-weight value", "err", 2200)
        return false
    end
    if not apply_runtime_config(patch_for_path(path, selected), label .. " update failed") then
        return
    end
    appearance_notify(label .. ": " .. tostring(selected), "info", 1500)
end



local GROUP_BORDER_PALETTE = {
    { name = "Ice", value = 0xFF30C8FF },
    { name = "Violet", value = 0xFF9366FF },
    { name = "Rose", value = 0xFFFF5CA8 },
    { name = "Mint", value = 0xFF55DDAA },
    { name = "Amber", value = 0xFFFFB454 },
    { name = "White", value = 0xFFFFFFFF },
}

-- BLUR: MainMod + Shift ---------------------------------------------------
-- Shift+=/- -> opacity (legacy); Alt+=/- -> blur size
-- Shift+[/]  -> previous / next blur variant
-- Shift+;/' -> blur passes; Shift+,/. -> brightness
bind_appearance(vars.mainMod .. " + SHIFT + EQUAL", function()
    update_opacity(1)
end, { repeating = true })
bind_appearance(vars.mainMod .. " + SHIFT + MINUS", function()
    update_opacity(-1)
end, { repeating = true })
bind_appearance(vars.mainMod .. " + SHIFT + BRACKETLEFT", function()
    cycle_blur_variant(-1)
end)
bind_appearance(vars.mainMod .. " + SHIFT + BRACKETRIGHT", function()
    cycle_blur_variant(1)
end)
bind_appearance(vars.mainMod .. " + SHIFT + SPACE", function()
    toggle_value("decoration.blur.enabled", "Window blur")
end)
bind_appearance(vars.mainMod .. " + SHIFT + SEMICOLON", function()
    update_number("decoration.blur.passes", -1, "Blur passes", 1, 1, math.huge, 0, { enable_blur = true })
end, { repeating = true })
bind_appearance(vars.mainMod .. " + SHIFT + APOSTROPHE", function()
    update_number("decoration.blur.passes", 1, "Blur passes", 1, 1, math.huge, 0, { enable_blur = true })
end, { repeating = true })
bind_appearance(vars.mainMod .. " + SHIFT + COMMA", function()
    update_number("decoration.blur.brightness", -1, "Blur brightness", 0.05, 0.0, 2.0, 2, { enable_blur = true })
end, { repeating = true })
bind_appearance(vars.mainMod .. " + SHIFT + PERIOD", function()
    update_number("decoration.blur.brightness", 1, "Blur brightness", 0.05, 0.0, 2.0, 2, { enable_blur = true })
end, { repeating = true })

-- FINE BLUR: MainMod + Shift + Ctrl --------------------------------------
-- Numpad 1/2 noise · [/] contrast · ;/' vibrancy · ,/. vibrancy darkness
local fine_blur_controls = {
    { key = "KP_2", path = "decoration.blur.noise", direction = 1, step = 0.01, min = 0, max = 1, decimals = 2, label = "Blur noise" },
    { key = "KP_1", path = "decoration.blur.noise", direction = -1, step = 0.01, min = 0, max = 1, decimals = 2, label = "Blur noise" },
    { key = "BRACKETLEFT", path = "decoration.blur.contrast", direction = -1, step = 0.05, min = 0, max = 2, decimals = 2, label = "Blur contrast" },
    { key = "BRACKETRIGHT", path = "decoration.blur.contrast", direction = 1, step = 0.05, min = 0, max = 2, decimals = 2, label = "Blur contrast" },
    { key = "SEMICOLON", path = "decoration.blur.vibrancy", direction = -1, step = 0.05, min = 0, max = 1, decimals = 2, label = "Blur vibrancy" },
    { key = "APOSTROPHE", path = "decoration.blur.vibrancy", direction = 1, step = 0.05, min = 0, max = 1, decimals = 2, label = "Blur vibrancy" },
    { key = "COMMA", path = "decoration.blur.vibrancy_darkness", direction = -1, step = 0.05, min = 0, max = 1, decimals = 2, label = "Blur dark vibrancy" },
    { key = "PERIOD", path = "decoration.blur.vibrancy_darkness", direction = 1, step = 0.05, min = 0, max = 1, decimals = 2, label = "Blur dark vibrancy" },
}
for _, control in ipairs(fine_blur_controls) do
    local chord = vars.mainMod .. " + SHIFT + CTRL + " .. control.key
    bind_appearance(chord, function()
        update_number(
            control.path, control.direction, control.label, control.step,
            control.min, control.max, control.decimals, { enable_blur = true }
        )
    end, { repeating = true })
    
end

-- Fine blur thresholds and feature toggles. Values use documented 0..1 ranges.
bind_appearance(vars.mainMod .. " + SHIFT + CTRL + KP_4", function()
    update_number("decoration.blur.popups_ignorealpha", 1, "Popup blur threshold", 0.05, 0, 1, 2, { enable_blur = true })
end, { repeating = true })
bind_appearance(vars.mainMod .. " + SHIFT + CTRL + KP_3", function()
    update_number("decoration.blur.popups_ignorealpha", -1, "Popup blur threshold", 0.05, 0, 1, 2, { enable_blur = true })
end, { repeating = true })
bind_appearance(vars.mainMod .. " + SHIFT + CTRL + KP_6", function()
    update_number("decoration.blur.input_methods_ignorealpha", 1, "Input blur threshold", 0.05, 0, 1, 2, { enable_blur = true })
end, { repeating = true })
bind_appearance(vars.mainMod .. " + SHIFT + CTRL + KP_5", function()
    update_number("decoration.blur.input_methods_ignorealpha", -1, "Input blur threshold", 0.05, 0, 1, 2, { enable_blur = true })
end, { repeating = true })
bind_appearance(vars.mainMod .. " + SHIFT + CTRL + I", function()
    toggle_value("decoration.blur.ignore_opacity", "Blur ignores opacity", { enable_blur = true })
end)
bind_appearance(vars.mainMod .. " + SHIFT + CTRL + X", function()
    toggle_value("decoration.blur.xray", "Blur X-Ray", { enable_blur = true })
end)
bind_appearance(vars.mainMod .. " + SHIFT + CTRL + P", function()
    toggle_value("decoration.blur.popups", "Popup blur", { enable_blur = true })
end)
bind_appearance(vars.mainMod .. " + SHIFT + CTRL + S", function()
    toggle_value("decoration.blur.special", "Special workspace blur", { enable_blur = true })
end)
bind_appearance(vars.mainMod .. " + SHIFT + CTRL + N", function()
    toggle_value("decoration.blur.new_optimizations", "Blur optimizations", { enable_blur = true })
end)
bind_appearance(vars.mainMod .. " + SHIFT + CTRL + M", function()
    toggle_value("decoration.blur.input_methods", "Input-method blur", { enable_blur = true })
end)
bind_appearance(vars.mainMod .. " + SHIFT + CTRL + O", function()
    toggle_value("decoration.blur.proportional", "Proportional blur", { enable_blur = true })
end)

-- ACTIVE VARIANT TUNING: MainMod + Shift + Alt ----------------------------
-- [/] ;/' ,/. and three numpad pairs tune the selected variant's parameters.
-- KP_7/8 and KP_9/0 cycle the selected variant's color channels when available.
bind_appearance(vars.mainMod .. " + ALT + SHIFT + EQUAL", function()
    update_number("decoration.blur.passes", 1, "Blur passes", 1, 1, math.huge, 0, { enable_blur = true })
end, { repeating = true })
bind_appearance(vars.mainMod .. " + ALT + SHIFT + MINUS", function()
    update_number("decoration.blur.passes", -1, "Blur passes", 1, 1, math.huge, 0, { enable_blur = true })
end, { repeating = true })

-- Preserve the original numpad aliases for blur passes.
bind_appearance(vars.mainMod .. " + ALT + SHIFT + KP_ADD", function()
    update_number("decoration.blur.passes", 1, "Blur passes", 1, 1, math.huge, 0, { enable_blur = true })
end, { repeating = true })
bind_appearance(vars.mainMod .. " + ALT + SHIFT + KP_SUBTRACT", function()
    update_number("decoration.blur.passes", -1, "Blur passes", 1, 1, math.huge, 0, { enable_blur = true })
end, { repeating = true })

for index, keys in ipairs(VARIANT_TUNING_KEYS) do
    local decrease_chord = vars.mainMod .. " + SHIFT + ALT + " .. keys.decrease
    local increase_chord = vars.mainMod .. " + SHIFT + ALT + " .. keys.increase
    bind_appearance(decrease_chord, function()
        tune_active_blur_variant(index, -1)
    end, { repeating = true })
    bind_appearance(increase_chord, function()
        tune_active_blur_variant(index, 1)
    end, { repeating = true })
end

bind_appearance(vars.mainMod .. " + SHIFT + ALT + KP_7", function()
    cycle_blur_color("primary", -1)
end)
bind_appearance(vars.mainMod .. " + SHIFT + ALT + KP_8", function()
    cycle_blur_color("primary", 1)
end)
bind_appearance(vars.mainMod .. " + SHIFT + ALT + KP_9", function()
    cycle_blur_color("secondary", -1)
end)
bind_appearance(vars.mainMod .. " + SHIFT + ALT + KP_0", function()
    cycle_blur_color("secondary", 1)
end)

-- GEOMETRY: MainMod + Ctrl -----------------------------------------------
-- =/- outer gaps · [/] inner gaps · ;/' rounding · ,/. border thickness
bind_appearance(vars.mainMod .. " + CTRL + EQUAL", function()
    update_gap("gaps_out", 1, "Outer gaps")
end, { repeating = true })
bind_appearance(vars.mainMod .. " + CTRL + MINUS", function()
    update_gap("gaps_out", -1, "Outer gaps")
end, { repeating = true })

-- Preserve the original outer-gap numpad aliases.
bind_appearance(vars.mainMod .. " + CTRL + KP_ADD", function()
    update_gap("gaps_out", 1, "Outer gaps")
end, { repeating = true })
bind_appearance(vars.mainMod .. " + CTRL + KP_SUBTRACT", function()
    update_gap("gaps_out", -1, "Outer gaps")
end, { repeating = true })

bind_appearance(vars.mainMod .. " + CTRL + BRACKETLEFT", function()
    update_gap("gaps_in", -1, "Inner gaps")
end, { repeating = true })
bind_appearance(vars.mainMod .. " + CTRL + BRACKETRIGHT", function()
    update_gap("gaps_in", 1, "Inner gaps")
end, { repeating = true })
bind_appearance(vars.mainMod .. " + CTRL + SEMICOLON", function()
    update_number("decoration.rounding", -1, "Window rounding", 1, ROUNDING_MIN, ROUNDING_MAX, 0, { suffix = "px" })
end, { repeating = true })
bind_appearance(vars.mainMod .. " + CTRL + APOSTROPHE", function()
    update_number("decoration.rounding", 1, "Window rounding", 1, ROUNDING_MIN, ROUNDING_MAX, 0, { suffix = "px" })
end, { repeating = true })
bind_appearance(vars.mainMod .. " + CTRL + COMMA", function()
    update_number("general.border_size", -1, "Border size", 1, BORDER_SIZE_MIN, BORDER_SIZE_MAX, 0, { suffix = "px" })
end, { repeating = true })
bind_appearance(vars.mainMod .. " + CTRL + PERIOD", function()
    update_number("general.border_size", 1, "Border size", 1, BORDER_SIZE_MIN, BORDER_SIZE_MAX, 0, { suffix = "px" })
end, { repeating = true })

-- Preserve the former inner-gap keys as aliases while the bracket keys offer
-- the new, easier-to-remember geometry group.
for _, key in ipairs({ "EQUAL", "KP_ADD" }) do
    local chord = vars.mainMod .. " + CTRL + SHIFT + " .. key
    bind_appearance(chord, function()
        update_gap("gaps_in", 1, "Inner gaps")
    end, { repeating = true })
end
for _, key in ipairs({ "MINUS", "KP_SUBTRACT" }) do
    local chord = vars.mainMod .. " + CTRL + SHIFT + " .. key
    bind_appearance(chord, function()
        update_gap("gaps_in", -1, "Inner gaps")
    end, { repeating = true })
end

-- Advanced geometry: corner curve, workspace gap and border behavior.
-- Keep the former Ctrl+Alt+=/- rounding shortcuts as aliases.
bind_appearance(vars.mainMod .. " + CTRL + ALT + EQUAL", function()
    update_number("decoration.rounding", 1, "Window rounding", 1, ROUNDING_MIN, ROUNDING_MAX, 0, { suffix = "px" })
end, { repeating = true })
bind_appearance(vars.mainMod .. " + CTRL + ALT + MINUS", function()
    update_number("decoration.rounding", -1, "Window rounding", 1, ROUNDING_MIN, ROUNDING_MAX, 0, { suffix = "px" })
end, { repeating = true })
bind_appearance(vars.mainMod .. " + CTRL + ALT + BRACKETLEFT", function()
    update_number("decoration.rounding_power", -1, "Rounding power", 0.25, ROUNDING_POWER_MIN, ROUNDING_POWER_MAX, 2)
end, { repeating = true })
bind_appearance(vars.mainMod .. " + CTRL + ALT + BRACKETRIGHT", function()
    update_number("decoration.rounding_power", 1, "Rounding power", 0.25, ROUNDING_POWER_MIN, ROUNDING_POWER_MAX, 2)
end, { repeating = true })
bind_appearance(vars.mainMod .. " + CTRL + ALT + SEMICOLON", function()
    update_number("general.gaps_workspaces", -1, "Workspace gaps", 1, 0, 100, 0, { suffix = "px" })
end, { repeating = true })
bind_appearance(vars.mainMod .. " + CTRL + ALT + APOSTROPHE", function()
    update_number("general.gaps_workspaces", 1, "Workspace gaps", 1, 0, 100, 0, { suffix = "px" })
end, { repeating = true })
bind_appearance(vars.mainMod .. " + CTRL + ALT + B", function()
    toggle_value("decoration.border_part_of_window", "Border part of window", { default = true })
end)
bind_appearance(vars.mainMod .. " + CTRL + ALT + COMMA", function()
    update_number("decoration.dim_around", -1, "Dim around", 0.05, 0, 1, 2)
end, { repeating = true })
bind_appearance(vars.mainMod .. " + CTRL + ALT + PERIOD", function()
    update_number("decoration.dim_around", 1, "Dim around", 0.05, 0, 1, 2)
end, { repeating = true })
bind_appearance(vars.mainMod .. " + CTRL + ALT + M", function()
    toggle_value("decoration.dim_modal", "Modal parent dimming", { default = true })
end)

-- GROUPBAR APPEARANCE: MainMod + Ctrl + Alt ------------------------------
-- Numeric keypad controls dimensions; letter keys toggle visual features.
local groupbar_numeric_controls = {
    { key = "KP_ADD", path = "group.groupbar.height", direction = 1, label = "Groupbar height", step = 1, min = 0, max = 64 },
    { key = "KP_SUBTRACT", path = "group.groupbar.height", direction = -1, label = "Groupbar height", step = 1, min = 0, max = 64 },
    { key = "KP_MULTIPLY", path = "group.groupbar.gaps_in", direction = 1, label = "Groupbar inner gaps", step = 1, min = 0, max = 20 },
    { key = "KP_DIVIDE", path = "group.groupbar.gaps_in", direction = -1, label = "Groupbar inner gaps", step = 1, min = 0, max = 20 },
    { key = "KP_1", path = "group.groupbar.gaps_out", direction = -1, label = "Groupbar outer gaps", step = 1, min = 0, max = 20 },
    { key = "KP_2", path = "group.groupbar.gaps_out", direction = 1, label = "Groupbar outer gaps", step = 1, min = 0, max = 20 },
    { key = "KP_3", path = "group.groupbar.indicator_height", direction = -1, label = "Groupbar indicator height", step = 1, min = 0, max = 64 },
    { key = "KP_4", path = "group.groupbar.indicator_height", direction = 1, label = "Groupbar indicator height", step = 1, min = 0, max = 64 },
    { key = "KP_5", path = "group.groupbar.indicator_gap", direction = -1, label = "Groupbar indicator gap", step = 1, min = 0, max = 64 },
    { key = "KP_6", path = "group.groupbar.indicator_gap", direction = 1, label = "Groupbar indicator gap", step = 1, min = 0, max = 64 },
    { key = "KP_7", path = "group.groupbar.font_size", direction = -1, label = "Groupbar font size", step = 1, min = 2, max = 64 },
    { key = "KP_8", path = "group.groupbar.font_size", direction = 1, label = "Groupbar font size", step = 1, min = 2, max = 64 },
    { key = "KP_9", path = "group.groupbar.gradient_rounding", direction = -1, label = "Groupbar gradient rounding", step = 1, min = 0, max = 100 },
    { key = "KP_0", path = "group.groupbar.gradient_rounding", direction = 1, label = "Groupbar gradient rounding", step = 1, min = 0, max = 100 },
    { key = "F5", path = "group.groupbar.rounding_power", direction = -1, label = "Groupbar rounding power", step = 0.25, min = 1, max = 10, decimals = 2 },
    { key = "F6", path = "group.groupbar.rounding_power", direction = 1, label = "Groupbar rounding power", step = 0.25, min = 1, max = 10, decimals = 2 },
    { key = "F7", path = "group.groupbar.gradient_rounding_power", direction = -1, label = "Groupbar gradient curve", step = 0.25, min = 1, max = 10, decimals = 2 },
    { key = "F8", path = "group.groupbar.gradient_rounding_power", direction = 1, label = "Groupbar gradient curve", step = 0.25, min = 1, max = 10, decimals = 2 },
    { key = "F9", path = "group.groupbar.text_offset", direction = -1, label = "Groupbar text offset", step = 1, min = -20, max = 20 },
    { key = "F10", path = "group.groupbar.text_offset", direction = 1, label = "Groupbar text offset", step = 1, min = -20, max = 20 },
    { key = "F11", path = "group.groupbar.text_padding", direction = -1, label = "Groupbar text padding", step = 1, min = 0, max = 22 },
    { key = "F12", path = "group.groupbar.text_padding", direction = 1, label = "Groupbar text padding", step = 1, min = 0, max = 22 },
    { key = "KP_ENTER", path = "group.groupbar.priority", direction = 1, label = "Groupbar priority", step = 1, min = 0, max = 6 },
    { key = "KP_DECIMAL", path = "group.groupbar.priority", direction = -1, label = "Groupbar priority", step = 1, min = 0, max = 6 },
    { key = "Q", path = "group.groupbar.rounding", direction = -1, label = "Groupbar indicator rounding", step = 1, min = 0, max = 40 },
    { key = "W", path = "group.groupbar.rounding", direction = 1, label = "Groupbar indicator rounding", step = 1, min = 0, max = 40 },
    { key = "Z", path = "group.groupbar.gradient_rounding", direction = -1, label = "Groupbar gradient rounding", step = 1, min = 0, max = 100 },
    { key = "X", path = "group.groupbar.gradient_rounding", direction = 1, label = "Groupbar gradient rounding", step = 1, min = 0, max = 100 },
}

for _, control in ipairs(groupbar_numeric_controls) do
    local chord = vars.mainMod .. " + CTRL + ALT + " .. control.key
    bind_appearance(chord, function()
        update_number(
            control.path,
            control.direction,
            control.label,
            control.step,
            control.min,
            control.max,
            control.decimals or 0
        )
    end, { repeating = true })
    
end

local groupbar_toggles = {
    { key = "E", path = "group.groupbar.enabled", label = "Groupbar", default = true },
    { key = "F", path = "group.groupbar.blur", label = "Groupbar blur" },
    { key = "G", path = "group.groupbar.gradients", label = "Groupbar gradients" },
    { key = "R", path = "group.groupbar.gradient_round_only_edges", label = "Groupbar gradient edge rounding", default = true },
    { key = "U", path = "group.groupbar.keep_upper_gap", label = "Groupbar upper gap", default = true },
    { key = "O", path = "group.groupbar.disable_when_only", label = "Hide single-window groupbar" },
    { key = "I", path = "group.groupbar.round_only_edges", label = "Groupbar indicator edge rounding", default = true },
    { key = "S", path = "group.groupbar.stacked", label = "Stacked groupbar" },
    { key = "T", path = "group.groupbar.render_titles", label = "Groupbar titles", default = true },
    { key = "V", path = "group.groupbar.scrolling", label = "Groupbar scrolling", default = true },
    { key = "N", path = "group.groupbar.middle_click_close", label = "Groupbar middle-click close", default = true },
}

for _, control in ipairs(groupbar_toggles) do
    local chord = vars.mainMod .. " + CTRL + ALT + " .. control.key
    bind_appearance(chord, function()
        toggle_value(control.path, control.label, { default = control.default })
    end)
    
end

bind_appearance(vars.mainMod .. " + CTRL + ALT + F1", function()
    cycle_font_weight("group.groupbar.font_weight_active", "Groupbar active font weight", -1)
end)
bind_appearance(vars.mainMod .. " + CTRL + ALT + F2", function()
    cycle_font_weight("group.groupbar.font_weight_active", "Groupbar active font weight", 1)
end)
bind_appearance(vars.mainMod .. " + CTRL + ALT + F3", function()
    cycle_font_weight("group.groupbar.font_weight_inactive", "Groupbar inactive font weight", -1)
end)
bind_appearance(vars.mainMod .. " + CTRL + ALT + F4", function()
    cycle_font_weight("group.groupbar.font_weight_inactive", "Groupbar inactive font weight", 1)
end)

-- EFFECTS / OPACITY: MainMod + Alt ---------------------------------------
-- Legacy =/- blur size · [/] fullscreen opacity · ;/' inactive dim · ,/. special dim
bind_appearance(vars.mainMod .. " + ALT + EQUAL", function()
    update_number("decoration.blur.size", 1, "Blur size", 1, 1, math.huge, 0, { enable_blur = true })
end, { repeating = true })
bind_appearance(vars.mainMod .. " + ALT + MINUS", function()
    update_number("decoration.blur.size", -1, "Blur size", 1, 1, math.huge, 0, { enable_blur = true })
end, { repeating = true })
bind_appearance(vars.mainMod .. " + ALT + BRACKETLEFT", function()
    update_number("decoration.fullscreen_opacity", -1, "Fullscreen opacity", 0.02, 0, 1, 2)
end, { repeating = true })
bind_appearance(vars.mainMod .. " + ALT + BRACKETRIGHT", function()
    update_number("decoration.fullscreen_opacity", 1, "Fullscreen opacity", 0.02, 0, 1, 2)
end, { repeating = true })
bind_appearance(vars.mainMod .. " + ALT + SEMICOLON", function()
    update_number("decoration.dim_strength", -1, "Inactive dim", 0.05, 0, 1, 2, { enable_dim = true })
end, { repeating = true })
bind_appearance(vars.mainMod .. " + ALT + APOSTROPHE", function()
    update_number("decoration.dim_strength", 1, "Inactive dim", 0.05, 0, 1, 2, { enable_dim = true })
end, { repeating = true })
bind_appearance(vars.mainMod .. " + ALT + COMMA", function()
    update_number("decoration.dim_special", -1, "Special workspace dim", 0.05, 0, 1, 2)
end, { repeating = true })
bind_appearance(vars.mainMod .. " + ALT + PERIOD", function()
    update_number("decoration.dim_special", 1, "Special workspace dim", 0.05, 0, 1, 2)
end, { repeating = true })
bind_appearance(vars.mainMod .. " + ALT + D", function()
    toggle_value("decoration.dim_inactive", "Inactive window dimming")
end)

-- Glow, motion blur and wobble feature toggles.
-- G/F cycle active glow color; F1/F2 cycle inactive glow color.
bind_appearance(vars.mainMod .. " + ALT + G", function()
    toggle_value("decoration.glow.enabled", "Window glow")
end)
bind_appearance(vars.mainMod .. " + ALT + M", function()
    toggle_value("decoration.motion_blur.enabled", "Motion blur")
end)
bind_appearance(vars.mainMod .. " + ALT + W", function()
    toggle_value("decoration.wobble.enabled", "Wobble")
end)
bind_appearance(vars.mainMod .. " + ALT + SHIFT + G", function()
    cycle_glow_color("active", 1)
end)
bind_appearance(vars.mainMod .. " + ALT + SHIFT + F", function()
    cycle_glow_color("active", -1)
end)
bind_appearance(vars.mainMod .. " + ALT + SHIFT + F1", function()
    cycle_glow_color("inactive", -1)
end)
bind_appearance(vars.mainMod .. " + ALT + SHIFT + F2", function()
    cycle_glow_color("inactive", 1)
end)
bind_appearance(vars.mainMod .. " + ALT + KP_ADD", function()
    update_number("decoration.glow.range", 1, "Glow range", 1, 0, 100, 0, { enable_glow = true, suffix = "px" })
end, { repeating = true })
bind_appearance(vars.mainMod .. " + ALT + KP_SUBTRACT", function()
    update_number("decoration.glow.range", -1, "Glow range", 1, 0, 100, 0, { enable_glow = true, suffix = "px" })
end, { repeating = true })
bind_appearance(vars.mainMod .. " + ALT + KP_MULTIPLY", function()
    update_number("decoration.glow.render_power", 1, "Glow render power", 1, 1, 4, 0, { enable_glow = true })
end, { repeating = true })
bind_appearance(vars.mainMod .. " + ALT + KP_DIVIDE", function()
    update_number("decoration.glow.render_power", -1, "Glow render power", 1, 1, 4, 0, { enable_glow = true })
end, { repeating = true })

-- Noctalia-owned colors are deliberately not exposed as manual controls.
-- This avoids runtime/profile overrides of noctalia.lua's active theme colors.
-- No-group borders remain independent Hyprland colors and may be adjusted.
bind_appearance(vars.mainMod .. " + CTRL + ALT + SHIFT + Y", function()
    cycle_appearance_color("general.col.nogroup_border", "No-group inactive border", GROUP_BORDER_PALETTE, 1)
end)
bind_appearance(vars.mainMod .. " + CTRL + ALT + SHIFT + U", function()
    cycle_appearance_color("general.col.nogroup_border_active", "No-group active border", GROUP_BORDER_PALETTE, 1)
end)

-- DYNAMIC EFFECTS: MainMod + Ctrl + Alt + Shift -------------------------
-- The extra Ctrl layer keeps these controls distinct from active blur-variant
-- tuning (MainMod + Shift + Alt), which uses the same bracket/semicolon keys.
-- Numpad aliases for Blur Passes remain on the original three-modifier layer.
bind_appearance(vars.mainMod .. " + CTRL + ALT + SHIFT + BRACKETLEFT", function()
    update_number("decoration.wobble.intensity", -1, "Wobble intensity", 0.05, 0, 3, 2, { enable_wobble = true })
end, { repeating = true })
bind_appearance(vars.mainMod .. " + CTRL + ALT + SHIFT + BRACKETRIGHT", function()
    update_number("decoration.wobble.intensity", 1, "Wobble intensity", 0.05, 0, 3, 2, { enable_wobble = true })
end, { repeating = true })
bind_appearance(vars.mainMod .. " + CTRL + ALT + SHIFT + SEMICOLON", function()
    update_number("decoration.wobble.stiffness", -1, "Wobble stiffness", 10, 0.0001, 1000, 4, { enable_wobble = true })
end, { repeating = true })
bind_appearance(vars.mainMod .. " + CTRL + ALT + SHIFT + APOSTROPHE", function()
    update_number("decoration.wobble.stiffness", 1, "Wobble stiffness", 10, 0.0001, 1000, 4, { enable_wobble = true })
end, { repeating = true })
bind_appearance(vars.mainMod .. " + CTRL + ALT + SHIFT + COMMA", function()
    update_number("decoration.wobble.damping", -1, "Wobble damping", 0.5, 0, 1000, 1, { enable_wobble = true })
end, { repeating = true })
bind_appearance(vars.mainMod .. " + CTRL + ALT + SHIFT + PERIOD", function()
    update_number("decoration.wobble.damping", 1, "Wobble damping", 0.5, 0, 1000, 1, { enable_wobble = true })
end, { repeating = true })

bind_appearance(vars.mainMod .. " + CTRL + ALT + SHIFT + KP_MULTIPLY", function()
    update_number("decoration.motion_blur.samples", 1, "Motion blur samples", 1, 1, 64, 0, { enable_motion_blur = true })
end, { repeating = true })
bind_appearance(vars.mainMod .. " + CTRL + ALT + SHIFT + KP_DIVIDE", function()
    update_number("decoration.motion_blur.samples", -1, "Motion blur samples", 1, 1, 64, 0, { enable_motion_blur = true })
end, { repeating = true })

bind_appearance(vars.mainMod .. " + CTRL + ALT + SHIFT + KP_1", function()
    update_number("decoration.wobble.mesh", -1, "Wobble mesh", 1, 2, 32, 0, { enable_wobble = true })
end, { repeating = true })
bind_appearance(vars.mainMod .. " + CTRL + ALT + SHIFT + KP_2", function()
    update_number("decoration.wobble.mesh", 1, "Wobble mesh", 1, 2, 32, 0, { enable_wobble = true })
end, { repeating = true })
bind_appearance(vars.mainMod .. " + CTRL + ALT + SHIFT + KP_4", function()
    update_number("decoration.wobble.mass", -1, "Wobble mass", 0.1, 0.0001, 1000, 2, { enable_wobble = true })
end, { repeating = true })
bind_appearance(vars.mainMod .. " + CTRL + ALT + SHIFT + KP_5", function()
    update_number("decoration.wobble.mass", 1, "Wobble mass", 0.1, 0.0001, 1000, 2, { enable_wobble = true })
end, { repeating = true })
bind_appearance(vars.mainMod .. " + CTRL + ALT + SHIFT + KP_7", function()
    update_number("decoration.wobble.value_epsilon", -1, "Wobble value epsilon", 0.05, 0, 100, 2, { enable_wobble = true })
end, { repeating = true })
bind_appearance(vars.mainMod .. " + CTRL + ALT + SHIFT + KP_8", function()
    update_number("decoration.wobble.value_epsilon", 1, "Wobble value epsilon", 0.05, 0, 100, 2, { enable_wobble = true })
end, { repeating = true })
bind_appearance(vars.mainMod .. " + CTRL + ALT + SHIFT + KP_6", function()
    update_number("decoration.wobble.velocity_epsilon", -1, "Wobble velocity epsilon", 0.5, 0, 1000, 1, { enable_wobble = true })
end, { repeating = true })
bind_appearance(vars.mainMod .. " + CTRL + ALT + SHIFT + KP_9", function()
    update_number("decoration.wobble.velocity_epsilon", 1, "Wobble velocity epsilon", 0.5, 0, 1000, 1, { enable_wobble = true })
end, { repeating = true })
