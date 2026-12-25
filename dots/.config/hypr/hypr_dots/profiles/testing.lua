-- CachyOS Hyprland + Noctalia inspired default profile.
-- Values are adapted from the official CachyOS cachyos-hypr-noctalia defaults.
-- This profile only controls Hyprland appearance and animations. Noctalia's
-- bar/widgets/theme remain controlled by ~/.config/noctalia/config.toml and
-- the project's noctalia.lua integration; profile switching does not rewrite
-- user shell configuration.
--
-- This file is auto-discovered by theme_registry.lua. Do not add it to
-- variables.lua unless the user explicitly requests a custom cycle position.

return {
    name = "CachyOS Testing",
    order = 1000,
    appearance = {
        general = {
            gaps_in = 3,
            gaps_out = 8,
            border_size = 2,
            extend_border_grab_area = 10,
            resize_on_border = true,
        },
        decoration = {
            dim_special = 0.3,
            rounding = 10,
            active_opacity = 0.95,
            inactive_opacity = 0.85,
            fullscreen_opacity = 1.0,
            blur = {
                enabled = true,
                size = 5,
                passes = 4,
                special = true,
            },
            -- Shadows stay disabled by this project's global low-resource policy.
        },
    },
    animation = {
        workspace_direction = "vertical",
        window_style = "slide",
        curve = "testing_quick",
        kind = "bezier",
        speed = 3,
        workspace_distance = "12%",
        settings = {
            global = {
                speed = 3,
                kind = "bezier",
                curve = "testing_quick",
            },
            windows = {
                speed = 3,
                kind = "spring",
                curve = "testing_easy",
                style = "slide",
            },
            workspaces = {
                speed = 5,
                kind = "bezier",
                curve = "testing_quick",
                style = "slide",
            },
            specialWorkspaceIn = {
                speed = 2,
                kind = "bezier",
                curve = "testing_quick",
                style = "slide top",
            },
            specialWorkspaceOut = {
                speed = 2,
                kind = "bezier",
                curve = "testing_quick",
                style = "slide bottom",
            },
        },
    },
    curves = {
        { name = "testing_ease_out_quint", definition = {
            type = "bezier", points = { {0.23, 1.0}, {0.32, 1.0} },
        } },
        { name = "testing_ease_in_out_cubic", definition = {
            type = "bezier", points = { {0.65, 0.05}, {0.36, 1.0} },
        } },
        { name = "testing_linear", definition = {
            type = "bezier", points = { {0.0, 0.0}, {1.0, 1.0} },
        } },
        { name = "testing_almost_linear", definition = {
            type = "bezier", points = { {0.5, 0.5}, {0.75, 1.0} },
        } },
        { name = "testing_quick", definition = {
            type = "bezier", points = { {0.15, 0.0}, {0.1, 1.0} },
        } },
        { name = "testing_overshoot", definition = {
            type = "bezier", points = { {0.5, 0.9}, {0.1, 1.1} },
        } },
        { name = "testing_easy", definition = {
            type = "spring", mass = 1.0, stiffness = 500.0, damping = 35.0,
        } },
        { name = "testing_rubber", definition = {
            type = "spring", mass = 1.0, stiffness = 200.0, damping = 15.0,
        } },
    },
}
