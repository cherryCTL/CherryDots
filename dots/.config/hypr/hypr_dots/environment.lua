local function set_environment(name, value)
    if hl.env(name, value) == false then
        error("Hyprland rejected environment variable " .. name)
    end
end

set_environment("XCURSOR_SIZE", "35")
set_environment("HYPRCURSOR_SIZE","35")

set_environment("QT_QPA_PLATFORMTHEME", "gtk3")

set_environment("QS_ICON_THEME", "Papirus")

set_environment("GDK_WAYLAND_DISABLE", "ext_background_effect_manager_v1")


set_environment("XCURSOR_THEME", "Cyan")
set_environment("HYPRCURSOR_THEME", "Cyan")

--set_environment("XCURSOR_THEME", "teto")
--set_environment("HYPRCURSOR_THEME", "teto")

--set_environment("XCURSOR_THEME", "Dot-Dark")
--set_environment("HYPRCURSOR_THEME", "Dot-Dark")

--set_environment("XCURSOR_THEME", "Dot-Light")
--set_environment("HYPRCURSOR_THEME", "Dot-Light")

--set_environment("XCURSOR_THEME", "Dot-Transparent")
--set_environment("HYPRCURSOR_THEME", "Dot-Transparent")
--set_environment("XCURSOR_THEME", "nier_xcursors")
--set_environment("HYPRCURSOR_THEME", "nier_hyprcursors")


