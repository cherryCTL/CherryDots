-- Silk theme.
-- Edit the appearance and animation sections here; no central profile table is needed.
-- New profile files are auto-discovered and appended to the cycle using `order`.
-- Do not edit variables.lua unless the user explicitly requests custom ordering.

return {
    name = 'Silk',
    order = 20,
    appearance = {
            general = {
                border_size = 2,
                gaps_in = 7,
                gaps_out = 11,
            },
            decoration = {
                wobble = {
                    enabled = false,
                },
                active_opacity = 0.92,
                inactive_opacity = 0.90,
                fullscreen_opacity = 1.0,
                rounding = 14,
                rounding_power = 4,

                shadow = {
                    enabled = false,
                },

                blur = {
                    enabled = true,
                    variant = "kawase",
                    size = 2,
                    passes = 1,
                    noise = 0.008,
                    contrast = 1.05,
                    brightness = 1.03,
                    vibrancy = 0.16,
                    vibrancy_darkness = 0.12,
                    ignore_opacity = false,
                    new_optimizations = true,
                    xray = false,
                    popups = false,
                    special = false,

                },
            },
        },
    animation = {
        workspace_direction = "vertical",
        window_style = "slide",
        curve = "sakura_silk",
        kind = "spring",
        workspace_curve = "sakura_silk_workspace",
        speed = 3.2,
        workspace_distance = "14%",
        settings = {
            windows = { speed = 3.2 },
            windowsIn = { speed = 3.2 },
            windowsOut = { speed = 2.56 },
            windowsMove = { speed = 3.04 },
            layers = { speed = 3.2, style = "fade" },
            layersIn = { speed = 3.2, style = "fade" },
            layersOut = { speed = 2.56, style = "fade" },
            border = { speed = 2.24 },
            zoomFactor = { speed = 2.8 },
            monitorAdded = { speed = 3.04 },
        },
    },
    curves = {
        { name = "sakura_silk", definition = {
            type = "spring", mass = 1.0, stiffness = 180, damping = 26,
        } },
        { name = "sakura_silk_workspace", definition = {
            type = "bezier", points = { {0.215, 0.61}, {0.355, 1.0} },
        } },
    },
}
