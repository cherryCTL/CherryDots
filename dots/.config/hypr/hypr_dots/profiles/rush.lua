-- Rush theme.
-- Edit the appearance and animation sections here; no central profile table is needed.
-- New profile files are auto-discovered and appended to the cycle using `order`.
-- Do not edit variables.lua unless the user explicitly requests custom ordering.

return {
    name = 'Rush',
    order = 40,
    appearance = {
            general = {
                border_size = 2,
                gaps_in = 9,
                gaps_out = 14,
            },
            decoration = {
                wobble = {
                    enabled = false,
                },
                active_opacity = 0.97,
                inactive_opacity = 0.95,
                fullscreen_opacity = 1.0,
                rounding = 14,
                rounding_power = 4,

                shadow = {
                    enabled = false,
                },

                blur = {
                    enabled = true,
                    variant = "aurora",
                    size = 3,
                    passes = 1,
                    noise = 0.018,
                    contrast = 1.18,
                    brightness = 1.08,
                    vibrancy = 0.62,
                    vibrancy_darkness = 0.30,
                    ignore_opacity = true,
                    new_optimizations = true,
                    xray = false,
                    popups = false,
                    special = false,

                    aurora = {
                        color1 = "rgba(d5ffcc00)",
                        color2 = "rgba(4affffb4)",
                        intensity = 0.36,
                        speed = 0.45,
                    },
                },
            },
        },
    animation = {
        workspace_direction = "vertical",
        window_style = "gnomed",
        curve = "sakura_rush",
        kind = "bezier",
        -- Hyprland speed is a duration (deciseconds), so a slightly larger
        -- value makes the motion about 5-9% calmer without changing its curve.
        speed = 3.0,
        workspace_distance = "20%",
        settings = {
            windows = { speed = 3.2 },
            windowsIn = { speed = 3.2 },
            windowsOut = { speed = 2.6 },
            windowsMove = { speed = 2.8 },
            layers = { speed = 3.0, style = "slide bottom" },
            layersIn = { speed = 3.0, style = "slide bottom" },
            layersOut = { speed = 2.5, style = "slide bottom" },
            border = { speed = 2.1 },
            zoomFactor = { speed = 3.0 },
            monitorAdded = { speed = 3.4 },
        },
    },
    curves = {
        { name = "sakura_rush", definition = {
            type = "bezier", points = { {0.16, 1.0}, {0.30, 1.0} },
        } },
    },
}
