-- Jiggle theme.
-- Edit the appearance and animation sections here; no central profile table is needed.
-- New profile files are auto-discovered and appended to the cycle using `order`.
-- Do not edit variables.lua unless the user explicitly requests custom ordering.

return {
    name = 'Jiggle',
    order = 50,
    appearance = {
            general = {
                border_size = 2,
                gaps_in = 8,
                gaps_out = 12,
            },
            decoration = {
                -- Native Hyprland Compiz-style elastic window deformation.
                -- Elastic spring with a stronger but controlled wobble.
                wobble = {
                    enabled = true,
                    mesh = 10,
                    stiffness = 160.0,
                    damping = 8.0,
                    mass = 1.2,
                    intensity = 0.32,
                    value_epsilon = 0.20,
                    velocity_epsilon = 1.6,
                },
                active_opacity = 0.96,
                inactive_opacity = 0.94,
                fullscreen_opacity = 1.0,
                rounding = 12,
                rounding_power = 4,

                shadow = {
                    enabled = false,
                },

                blur = {
                    enabled = true,
                    variant = "prism",
                    size = 3,
                    passes = 1,
                    noise = 0.012,
                    contrast = 1.10,
                    brightness = 1.06,
                    vibrancy = 0.38,
                    vibrancy_darkness = 0.18,
                    ignore_opacity = true,
                    new_optimizations = true,
                    xray = false,
                    popups = false,
                    special = false,

                    glass = {
                        refraction = 11.0,
                        roughness = 0.48,
                        size = 56.0,
                    },
                },
            },
        },
    animation = {
        workspace_direction = "vertical",
        window_style = "popin 88%",
        curve = "sakura_jiggle",
        kind = "spring",
        speed = 3.4,
        workspace_distance = "22%",
        settings = {
            windows = { speed = 3.6 },
            windowsIn = { speed = 3.6 },
            windowsOut = { speed = 2.9 },
            windowsMove = { speed = 3.1 },
            layers = { speed = 3.5, style = "slide top" },
            layersIn = { speed = 3.5, style = "slide top" },
            layersOut = { speed = 2.8, style = "slide top" },
            border = { speed = 2.7 },
            zoomFactor = { speed = 3.4 },
            monitorAdded = { speed = 3.6 },
        },
    },
    curves = {
        { name = "sakura_jiggle", definition = {
            type = "spring", mass = 1.0, stiffness = 230, damping = 20.5,
        } },
    },
}
