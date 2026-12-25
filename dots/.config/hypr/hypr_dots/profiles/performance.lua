-- Performance theme.
-- Edit the appearance and animation sections here; no central profile table is needed.
-- New profile files are auto-discovered and appended to the cycle using `order`.
-- Do not edit variables.lua unless the user explicitly requests custom ordering.

return {
    name = 'Performance',
    order = 99,
    appearance = {
            general = {
                border_size = 1,
                gaps_in = 0,
                gaps_out = 0,
            },
            decoration = {
                active_opacity = 1.0,
                inactive_opacity = 1.0,
                fullscreen_opacity = 1.0,

                rounding = 0,
                rounding_power = 2,

                shadow = {
                    enabled = false,
                    range = 0,
                    render_power = 1,
                },

                glow = {
                    enabled = false,
                },

                wobble = {
                    enabled = false,
                },

                motion_blur = {
                    enabled = false,
                },

                blur = {
                    enabled = false,
                    variant = "kawase",
                    size = 1,
                    passes = 1,
                    noise = 0.0,
                    contrast = 1.0,
                    brightness = 1.0,
                    vibrancy = 0.0,
                    vibrancy_darkness = 0.0,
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
        disabled = true,
        window_style = "popin 99%",
        settings = {},
    },
    curves = {
        
    },
}
