
local input_result = hl.config({
    input = {
        kb_layout  = "us,ir",
        kb_variant = "",
        kb_model   = "",
        kb_options = "grp:win_space_toggle",
        kb_rules   = "",

        follow_mouse = 1,
        sensitivity = 0,
        --mouse scrolling sensitivity
        scroll_factor = 2.0,

        touchpad = {
            natural_scroll = false,
            scroll_factor = 0.45,
        },
    },
})

if input_result == false then
    error("Hyprland rejected the input configuration")
end
