local M = {}


M.mainMod = "SUPER"
M.secendMod = "ALT"

-- Built-in profile order used by MainMod+N / MainMod+Shift+N.
-- Add new profile IDs here to place them explicitly. Any discovered theme
-- omitted from this list is appended afterward using its file-level `order`.
-- Numbered custom_N snapshots are always appended after every built-in theme.
M.profile_order = {
    "normal",
    "silk",
    "lumen",
    "rush",
    "jiggle",
    "arctic",
    "performance",
}

-- Native Lua smart-power policy settings. Add unusual Linux power_supply
-- names here; no shell script or separate daemon is needed.
M.smart_power_policy = {
    interval_ms = 120000,
    start_delay_ms = 5000,
    notify_power_mode_changes = true,
    battery_supplies = { "BAT0", "BAT1", "BATC", "BATT" },
    adapter_supplies = {
        "AC", "AC0", "AC1", "ACAD", "ACDC", "ADP", "ADP0", "ADP1",
        "ACPI0003:00", "Mains", "USB", "USB_C", "USB_PD", "USB_PD_DRP",
        "CROS_USBPD_CHARGER0",
        "ucsi-source-psy-USBC000:001", "ucsi-source-psy-USBC000:002",
        "ucsi-source-psy-USBC001:001", "ucsi-source-psy-USBC001:002",
    },
}

local auto_lan = "hyprctl switchxkblayout all 0 && "

M.terminal = auto_lan .. "kitty"
M.fileManager = auto_lan .. "luciole"
M.menu_luncher = auto_lan .. "noctalia msg panel-open launcher"
M.browser = auto_lan .. "brave-origin --profile-directory='Default'  --new-window"
M.browser_private = auto_lan .. "brave-origin --incognito"
M.browser2 = auto_lan .. "brave-origin --profile-directory='Profile 1'  --new-window"
M.editor = "kate"
M.gameEngine = "godot"
M.resources = "resources"
M.processMonitor = M.terminal .. " htop"
M.screenshot1 = "noctalia msg screenshot-annotate"
M.screenshot2 = "noctalia msg screenshot-fullscreen"
M.emoji_picker = auto_lan .. "noctalia msg panel-open launcher /emo"
M.emoji_picker2 = auto_lan .. "noctalia msg panel-open launcher /kao"
M.lock_screen = auto_lan .. "noctalia msg session lock"
M.power = auto_lan .. "noctalia msg panel-open session"
M.setting = auto_lan .. "noctalia msg settings-open"
M.power_profile = "noctalia msg power-cycle"
M.wallpaper_menu = auto_lan .. "noctalia msg panel-toggle wallpaper"
M.wallpaper_next = "noctalia msg wallpaper-next"
M.wallpaper_prev = "noctalia msg wallpaper-previous"
M.wallpaper_rand = "noctalia msg wallpaper-random"
M.colorpicker = auto_lan .. "hyprpicker -a -f hex"


M.SystemUpdate = auto_lan .. [[kitty --title "System Update" bash -c '
#!/usr/bin/env bash
set -u

notify() {
    if command -v notify-send >/dev/null 2>&1; then
        notify-send "$@" || true
    fi
}

has_command() {
    command -v "$1" >/dev/null 2>&1
}

ask_update() {
    local manager="$1"
    local answer=""

    while true; do
        if IFS= read -r -t 20 -p "Update ${manager}? [Y/n] : " answer; then
            case "${answer,,}" in
                ""|y|yes)
                    printf "Yes. Updating %s.\n" "$manager"
                    return 0
                    ;;
                n|no)
                    printf "%s skipped.\n" "$manager"
                    return 1
                    ;;
                *)
                    printf "Please enter only y or n.\n"
                    ;;
            esac
        else
            printf "\nTimed out after 20 seconds. Defaulting to y for %s.\n" "$manager"
            return 0
        fi
    done
}

run_update() {
    local manager="$1"
    shift

    if ask_update "$manager"; then
        printf "\n===== Updating %s =====\n" "$manager"
        "$@"
        local status=$?
        if [ "$status" -ne 0 ]; then
            notify -u critical "System Update" "${manager} update failed (exit ${status}). Remaining updates were stopped."
            printf "\n%s update failed (exit %s); stopping to avoid continuing after an update error.\n" "$manager" "$status"
            return "$status"
        fi
        printf "===== %s update completed =====\n" "$manager"
    fi
    return 0
}

printf "Checking available package managers...\n"
if has_command pacman; then
    pacman_available=1
    printf "[available] pacman\n"
else
    pacman_available=0
    printf "[not installed] pacman — skipping\n"
fi

if has_command yay; then
    yay_available=1
    printf "[available] yay\n"
else
    yay_available=0
    printf "[not installed] yay — skipping\n"
fi

if has_command flatpak; then
    flatpak_available=1
    printf "[available] flatpak\n"
else
    flatpak_available=0
    printf "[not installed] flatpak — skipping\n"
fi

if [ "$pacman_available" -eq 0 ] && [ "$yay_available" -eq 0 ] && [ "$flatpak_available" -eq 0 ]; then
    notify -u critical "System Update" "None of pacman, yay, or flatpak is installed."
    printf "No supported package manager was found.\n"
    exit 1
fi

if [ "$pacman_available" -eq 1 ]; then
    run_update pacman sudo pacman -Syu || exit $?
fi

if [ "$yay_available" -eq 1 ]; then
    run_update yay yay -Syu || exit $?
fi

if [ "$flatpak_available" -eq 1 ]; then
    run_update flatpak flatpak update -y || exit $?
fi

printf "\nSelected update operations completed.\n"
notify "System Update" "Selected pacman, yay, and flatpak update operations completed."
sleep 2
' ]]


return M
