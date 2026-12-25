-- Normal theme.
-- Edit the appearance and animation sections here; no central profile table is needed.
-- New profile files are auto-discovered and appended to the cycle using `order`.
-- Do not edit variables.lua unless the user explicitly requests custom ordering.

return {
    name = 'Normal',
    order = 10,
    appearance = {
            general = {
                border_size = 2,
                gaps_in = 2,
                gaps_out = 8,
            },
            decoration = {
                -- Lightweight Normal: preserve its animation profile while
                -- disabling compositor-heavy visual effects.
                active_opacity = 1.0,
                inactive_opacity = 1.0,
                fullscreen_opacity = 1.0,
                rounding = 8,
                rounding_power = 3,

                shadow = {
                    enabled = false,
                },

                glow = {
                    enabled = false,
                },

                motion_blur = {
                    enabled = false,
                },

                wobble = {
                    enabled = false,
                },

                blur = {
                    enabled = false,
                },
            },
        },
    animation = {
        workspace_direction = "vertical",
        window_style = "popin 99%",
        curve = "sakura_normal",
        kind = "bezier",
        speed = 3.0,
        workspace_distance = "12%",
        settings = {
            windows = { speed = 2.2 },
            windowsIn = { speed = 2.0 },
            windowsOut = { speed = 1.6 },
            windowsMove = { speed = 2.8 },
            layers = { speed = 3.2, style = "fade" },
            layersIn = { speed = 3.2, style = "fade" },
            layersOut = { speed = 2.6, style = "fade" },
            border = { speed = 2.3 },
            zoomFactor = { speed = 2.8 },
            monitorAdded = { speed = 3.5 },
        },
    },
    curves = {
        { name = "sakura_normal", definition = {
            type = "bezier",
            points = { {0.22, 1.0}, {0.36, 1.0} },
        } },
    },
}
