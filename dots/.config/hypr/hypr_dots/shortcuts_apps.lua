local vars = require("hypr_dots.variables")
local register_bind = require("hypr_dots.shortcut_keys").register


-- Noctalia launcher is available from the configurable main modifier + F8.
local noctalia_action = hl.dsp.exec_cmd("noctalia")

register_bind(vars.mainMod .. " + F8", noctalia_action)


register_bind("Insert", hl.dsp.exec_cmd(vars.colorpicker))



register_bind(vars.mainMod .. " + R", hl.dsp.exec_cmd(vars.fileManager))



register_bind(vars.mainMod .. " + A", hl.dsp.exec_cmd(vars.menu_luncher))

register_bind(vars.mainMod .. " + D", hl.dsp.exec_cmd(vars.terminal))


register_bind(vars.mainMod .. " + S", hl.dsp.exec_cmd(vars.browser))

register_bind(vars.mainMod .. " + CTRL + S", hl.dsp.exec_cmd(vars.browser_private))

register_bind(vars.mainMod .. " + SHIFT + s", hl.dsp.exec_cmd(vars.browser2))

register_bind(vars.mainMod .. " + g", hl.dsp.exec_cmd(vars.gameEngine))

register_bind(vars.mainMod .. " + E", hl.dsp.exec_cmd(vars.editor))

register_bind("CTRL + SHIFT + ESCAPE", hl.dsp.exec_cmd(vars.resources))

register_bind(vars.mainMod .. " + ESCAPE", hl.dsp.exec_cmd(vars.processMonitor))

register_bind(vars.mainMod .. " + u", hl.dsp.exec_cmd(vars.SystemUpdate))

register_bind(vars.mainMod .. " + GRAVE", hl.dsp.exec_cmd(vars.emoji_picker))

register_bind(vars.mainMod .. " + SHIFT + GRAVE", hl.dsp.exec_cmd(vars.emoji_picker2))

register_bind("Print", hl.dsp.exec_cmd(vars.screenshot1))

register_bind("SHIFT + Print", hl.dsp.exec_cmd(vars.screenshot2))

register_bind("XF86PowerOff", hl.dsp.exec_cmd(vars.power))

register_bind(vars.mainMod .. " + SHIFT + p", hl.dsp.exec_cmd(vars.power))

register_bind(vars.mainMod .. " + i", hl.dsp.exec_cmd(vars.setting))

register_bind(vars.mainMod .. " + m", hl.dsp.exec_cmd(vars.wallpaper_menu))

register_bind(vars.mainMod .. " + comma", hl.dsp.exec_cmd(vars.wallpaper_prev))

register_bind(vars.mainMod .. " + period", hl.dsp.exec_cmd(vars.wallpaper_next))

register_bind(vars.mainMod .. " + slash", hl.dsp.exec_cmd(vars.wallpaper_rand))


-- Cycle Noctalia's system power profile. Power Saver applies an immutable
-- low-resource appearance/animation lock; Balanced and Performance stay user-controlled.
register_bind(vars.mainMod .. " + P", function()
    require("hypr_dots.profile_switcher").cycle_power_profile()
end)

-- Toggle the complete Smart Battery policy: automatic power-profile and
-- brightness management. The policy owns its state notification.
register_bind(vars.mainMod .. " + ALT + P", function()
    local policy = require("hypr_dots.battery_policy")
    policy.toggle_enabled()
end)
