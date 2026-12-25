-- Arctic theme.
-- Edit the appearance and animation sections here; no central profile table is needed.
-- New profile files are auto-discovered and appended to the cycle using `order`.
-- Do not edit variables.lua unless the user explicitly requests custom ordering.

return {
    name = 'Arctic',
    order = 60,
    appearance = {
            general = {
                border_size = 2,
                gaps_in = 6,
                gaps_out = 10,
            },
            decoration = {
                wobble = {
                    enabled = false,
                },
                active_opacity = 0.95,
                inactive_opacity = 0.93,
                fullscreen_opacity = 1.0,
                rounding = 16,
                rounding_power = 4,

                shadow = {
                    enabled = false,
                },

                blur = {
                    enabled = true,
                    variant = "frost",
                    size = 3,
                    passes = 1,
                    noise = 0.015,
                    contrast = 1.12,
                    brightness = 1.07,
                    vibrancy = 0.22,
                    vibrancy_darkness = 0.25,
                    ignore_opacity = true,
                    new_optimizations = true,
                    xray = false,
                    popups = false,
                    special = false,
                },
            },
        },
    animation = {
        workspace_direction = "vertical",
        window_style = "slide right",
        curve = "sakura_arctic",
        kind = "spring",
        speed = 4.0,
        workspace_distance = "10%",
        settings = {
            windows = { speed = 4.1 },
            windowsIn = { speed = 4.1 },
            windowsOut = { speed = 3.3 },
            windowsMove = { speed = 3.7 },
            layers = { speed = 4.0, style = "slide bottom" },
            layersIn = { speed = 4.0, style = "slide bottom" },
            layersOut = { speed = 3.2, style = "slide bottom" },
            border = { speed = 2.8 },
            zoomFactor = { speed = 3.4 },
            monitorAdded = { speed = 3.8 },
        },
    },
    curves = {
        { name = "sakura_arctic", definition = {
            type = "spring", mass = 1.0, stiffness = 180, damping = 27.5,
        } },
    },
}
