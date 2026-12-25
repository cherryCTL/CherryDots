-- Lumen theme.
-- Edit the appearance and animation sections here; no central profile table is needed.
-- New profile files are auto-discovered and appended to the cycle using `order`.
-- Do not edit variables.lua unless the user explicitly requests custom ordering.

return {
    name = 'Lumen',
    order = 30,
    appearance = {
            general = {
                border_size = 2,
                gaps_in = 5,
                gaps_out = 8,
            },
            decoration = {
                wobble = {
                    enabled = false,
                },
                active_opacity = 0.98,
                inactive_opacity = 0.96,
                fullscreen_opacity = 1.0,
                rounding = 8,
                rounding_power = 3,

                shadow = {
                    enabled = false,
                },

                blur = {
                    enabled = true,
                    variant = "kawase",
                    size = 3,
                    passes = 1,
                    noise = 0.008,
                    contrast = 1.10,
                    brightness = 1.08,
                    vibrancy = 0.25,
                    vibrancy_darkness = 0.12,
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
        window_style = "slide bottom",
        curve = "sakura_lumen",
        kind = "bezier",
        -- A little more time plus a softer curve makes Lumen feel graceful,
        -- not abrupt. Workspace travel distance remains unchanged.
        speed = 3.8,
        workspace_distance = "16%",
        settings = {
            windows = { speed = 4.1 },
            windowsIn = { speed = 4.1 },
            windowsOut = { speed = 3.4 },
            windowsMove = { speed = 3.5 },
            layers = { speed = 3.9, style = "fade" },
            layersIn = { speed = 3.9, style = "fade" },
            layersOut = { speed = 3.1, style = "fade" },
            border = { speed = 3.0 },
            zoomFactor = { speed = 3.5 },
            monitorAdded = { speed = 4.0 },
        },
    },
    curves = {
        { name = "sakura_lumen", definition = {
            type = "bezier", points = { {0.25, 0.10}, {0.25, 1.0} },
        } },
    },
}
