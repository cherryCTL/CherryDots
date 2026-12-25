
local function register_monitor(config, label)
    if hl.monitor(config) == false then
        error("Hyprland rejected monitor configuration: " .. label)
    end
end

register_monitor({
    output   = "",
    mode     = "preferred",
    position = "auto",
    scale    = "1.0",
}, "preferred primary output")

--for crt tv
register_monitor({
    output   = "HDMI-A-1",
    mode     = "800x600@60",
    position = "auto",
    scale    = "0.7",
}, "HDMI-A-1 CRT profile")

local vars = require("hypr_dots.variables")
local register_bind = require("hypr_dots.shortcut_keys").register
register_bind(vars.mainMod .. " + MINUS", hl.dsp.focus({
    monitor = "HDMI-A-1",
}))
