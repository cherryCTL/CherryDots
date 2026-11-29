#!/usr/bin/env bash
# =============================================================================
#  Wild Rift Tuner
#  ADB display-profile manager for the Xiaomi Redmi Note 13 4G (sapphire)
#
#  __WILD_RIFT_TUNER_OWNED__
#
#  Profiles (fixed definitions, no snapshots are saved or restored):
#    Gaming : peak_refresh_rate 120.0 / min_refresh_rate 60.0,
#             logical display size 720x1600, logical density 293
#    Normal : peak_refresh_rate 120.0 / min_refresh_rate 120.0,
#             user_refresh_rate deleted, size + density overrides reset
#
#  Safety:
#    - Only model 23129RAA4G / codename sapphire may ever be modified.
#    - Every device command carries an explicitly verified serial (adb -s ...).
#    - Device identity is re-verified immediately before every modification.
#    - The state file is parsed as plain data and never executed.
#    - No root, no sudo, no custom icons, no snapshots.
#
#  Requires: bash >= 4.4, plus Android Platform Tools (adb) for device work.
# =============================================================================

# ----------------------------- strict mode -----------------------------------
set -u
set -o pipefail

if (( BASH_VERSINFO[0] < 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] < 4) )); then
    printf 'wildrift-tuner: bash 4.4 or newer is required.\n' >&2
    exit 1
fi

# ----------------------------- constants -------------------------------------
readonly APP_NAME="Wild Rift Tuner"
readonly TARGET_DISPLAY="Redmi Note 13 4G"
readonly TARGET_MARKETING="Xiaomi Redmi Note 13 4G"
readonly TARGET_MODEL="23129RAA4G"
readonly TARGET_CODENAME="sapphire"
readonly EXPECTED_BUILD="OS2.0.212.0.VNGMIXM"
readonly EXPECTED_ANDROID="15"

# Fixed profile values (spec 5.1 / 5.2)
readonly GAMING_PEAK="120.0"
readonly GAMING_MIN="60.0"
readonly GAMING_SIZE="720x1600"
readonly GAMING_DENSITY="293"
readonly NORMAL_PEAK="120.0"
readonly NORMAL_MIN="120.0"

# Locations (all per-user, never root)
readonly STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/wildrift-tuner"
readonly STATE_FILE="$STATE_DIR/state"
readonly INSTALL_BIN="$HOME/.local/bin/wildrift-tuner"
readonly APP_DIR="$HOME/.local/share/applications"
readonly APP_DESKTOP_FILE="$APP_DIR/wildrift-tuner.desktop"
readonly MANIFEST_FILE="$STATE_DIR/install-manifest"
readonly DESKTOP_SHORTCUT_NAME="Wild-Rift-Tuner.desktop"
readonly PREFERRED_ICON="input-gaming"

# Ownership markers used for safe install/remove decisions
readonly SCRIPT_MARKER="__WILD_RIFT_TUNER_OWNED__"
readonly DESKTOP_MARKER="X-WildRiftTuner=true"

readonly ADB_TIMEOUT="${WILD_RIFT_TUNER_TIMEOUT:-20}"

# ----------------------------- runtime state ---------------------------------
SESSION_SERIAL=""      # serial verified during this session (never trusted blindly)
CONN_STATUS="Not checked"

# Device discovery results (rebuilt on every scan)
DEV_SERIALS=()
DEV_STATES=()

# Identity query results
ID_MODEL="" ID_CODENAME="" ID_BUILD="" ID_RELEASE=""

# Read-back verification results
RB_PEAK="" RB_MIN="" RB_URR="" REPLY_VAL=""
WM_PHYS_SIZE="" WM_OVER_SIZE="" WM_PHYS_DENSITY="" WM_OVER_DENSITY=""

# Parsed state file (plain data, never executed)
STATE_SERIAL="" STATE_MODEL="" STATE_DEVICE="" STATE_PROFILE="" STATE_LAST=""

# Parsed install manifest
MAN_BIN="" MAN_APP_DESKTOP="" MAN_SHORTCUT="" MAN_DESKTOP_DIR=""

DESKTOP_DIR=""
ICON_NAME="$PREFERRED_ICON"
TMP_WORKDIR=""
HAVE_TIMEOUT=0

# ----------------------------- colors ----------------------------------------
C_RED="" C_GREEN="" C_YELLOW="" C_CYAN="" C_DIM="" C_BOLD="" C_RESET=""

init_colors() {
    if [[ -t 1 && -n "${TERM:-}" && "${TERM:-}" != "dumb" ]] && command -v tput >/dev/null 2>&1; then
        C_RED="$(tput setaf 1 2>/dev/null)"
        C_GREEN="$(tput setaf 2 2>/dev/null)"
        C_YELLOW="$(tput setaf 3 2>/dev/null)"
        C_CYAN="$(tput setaf 6 2>/dev/null)"
        C_DIM="$(tput setaf 8 2>/dev/null)"
        C_BOLD="$(tput bold 2>/dev/null)"
        C_RESET="$(tput sgr0 2>/dev/null)"
    fi
}

# ----------------------------- output helpers --------------------------------
msg_ok()   { printf '%s[+]%s %s\n' "$C_GREEN" "$C_RESET" "$*"; }
msg_err()  { printf '%s[x]%s %s\n' "$C_RED" "$C_RESET" "$*"; }
msg_warn() { printf '%s[!]%s %s\n' "$C_YELLOW" "$C_RESET" "$*"; }
msg_info() { printf '%s[i]%s %s\n' "$C_CYAN" "$C_RESET" "$*"; }
msg_step() { printf '%s    %s%s\n' "$C_DIM" "$*" "$C_RESET"; }

hr()      { printf '%s----------------------------------------%s\n' "$C_DIM" "$C_RESET"; }
hr_heavy(){ printf '%s========================================%s\n' "$C_CYAN" "$C_RESET"; }

section() { printf '\n%s--- %s ---%s\n' "$C_CYAN" "$*" "$C_RESET"; }

pause_prompt() {
    local reply=""
    printf '\n'
    if ! read -r reply; then
        printf '\n'
        exit 0
    fi
}

# ----------------------------- utilities -------------------------------------
float_eq() { # $1 actual, $2 expected -> numeric (float) equality
    awk -v a="$1" -v b="$2" 'BEGIN { exit !(a + 0 == b + 0) }'
}

validate_serial() { # $1 candidate serial -> 0 if it is a plausible adb serial
    [[ -n "${1:-}" && "$1" =~ ^[A-Za-z0-9._:-]+$ ]]
}

is_our_script() { # $1 file -> 0 if the file carries the Wild Rift Tuner marker
    [[ -f "$1" ]] && grep -q "$SCRIPT_MARKER" "$1" 2>/dev/null
}

is_our_desktop_file() { # $1 file -> 0 if the desktop entry carries our marker
    [[ -f "$1" ]] && grep -q "^${DESKTOP_MARKER}$" "$1" 2>/dev/null
}

now_stamp() { date +%Y-%m-%dT%H:%M:%S; }

usage() {
    cat <<'EOF'
Wild Rift Tuner is an interactive terminal utility.
It does not accept command-line options; start it without arguments:

    ./wildrift-tuner.sh
EOF
}

# ----------------------------- temp + signals --------------------------------
cleanup_tmp() {
    if [[ -n "$TMP_WORKDIR" && -d "$TMP_WORKDIR" ]]; then
        rm -rf -- "$TMP_WORKDIR"
    fi
    if [[ -d "$STATE_DIR" ]]; then
        rm -f -- "$STATE_DIR"/.state.* 2>/dev/null
    fi
}

on_interrupt() {
    printf '\n%s[!]%s Interrupted. No further commands were sent to any device.\n' "$C_YELLOW" "$C_RESET"
    exit 130
}

on_terminate() {
    printf '\n%s[!]%s Terminated. No further commands were sent to any device.\n' "$C_YELLOW" "$C_RESET"
    exit 143
}

setup_runtime() {
    init_colors
    TMP_WORKDIR="$(mktemp -d "${TMPDIR:-/tmp}/wildrift-tuner.XXXXXX")" || {
        printf 'wildrift-tuner: cannot create a temporary directory.\n' >&2
        exit 1
    }
    chmod 700 -- "$TMP_WORKDIR"
    trap cleanup_tmp EXIT
    trap on_interrupt INT
    trap on_terminate TERM
    if command -v timeout >/dev/null 2>&1; then
        HAVE_TIMEOUT=1
    fi
}

# =============================================================================
#  ADB layer
# =============================================================================
run_with_timeout() { # $1 seconds, rest: command
    local secs="$1"; shift
    if [[ "$HAVE_TIMEOUT" == 1 ]]; then
        timeout "$secs" "$@"
    else
        "$@"
    fi
}

require_adb() { # -> 0 when adb exists
    if ! command -v adb >/dev/null 2>&1; then
        msg_err "ADB (Android Platform Tools) was not found on this system."
        cat <<'EOF'

    Android Platform Tools (ADB) must be installed before device
    operations are possible. Examples:

      Debian / Ubuntu : sudo apt install adb
      Fedora          : sudo dnf install android-tools
      Arch Linux      : sudo pacman -S android-tools
      openSUSE        : sudo zypper install android-tools

      Or download the official tools from:
      https://developer.android.com/tools/releases/platform-tools
      and add the platform-tools directory to your PATH.

    No changes have been made.
EOF
        return 1
    fi
    return 0
}

start_adb_server() { # -> 0 when the server is running
    local rc=0
    run_with_timeout "$ADB_TIMEOUT" adb start-server >/dev/null 2>&1 || rc=$?
    if (( rc != 0 )); then
        msg_err "The ADB server failed to start (exit status $rc)."
        msg_warn "Check that ADB is installed correctly and that port 5037 is not blocked, then retry."
        return 1
    fi
    return 0
}

list_devices() { # fills DEV_SERIALS[] / DEV_STATES[]; -> 0 on successful scan
    local raw line
    if ! raw="$(run_with_timeout "$ADB_TIMEOUT" adb devices -l 2>/dev/null)"; then
        msg_err "'adb devices -l' failed."
        msg_warn "If the ADB server is stuck, run 'adb kill-server' and try again."
        return 1
    fi
    DEV_SERIALS=()
    DEV_STATES=()
    local -a fields=()
    local ser st
    while IFS= read -r line || [[ -n "$line" ]]; do
        line="${line%$'\r'}"
        [[ -z "$line" ]] && continue
        fields=()
        read -r -a fields <<< "$line" || true
        ser="${fields[0]:-}"
        st="${fields[1]:-}"
        # Skip headers, daemon notices, and anything that is not a device line.
        case "$ser" in
            "List"|"*"|"") continue ;;
        esac
        case "$st" in
            device|unauthorized|offline|recovery|sideload)
                DEV_SERIALS+=("$ser")
                DEV_STATES+=("$st")
                ;;
        esac
    done <<< "$raw"
    return 0
}

adb_getprop() { # $1 serial, $2 property -> REPLY_VAL; -> 0 if the query succeeded
    local raw
    if ! raw="$(run_with_timeout "$ADB_TIMEOUT" adb -s "$1" shell getprop "$2" 2>/dev/null)"; then
        return 1
    fi
    REPLY_VAL="$(printf '%s' "$raw" | tr -d '\r\n')"
    return 0
}

settings_get() { # $1 serial, $2 key -> REPLY_VAL; -> 0 if the query succeeded
    local raw
    if ! raw="$(run_with_timeout "$ADB_TIMEOUT" adb -s "$1" shell settings get system "$2" 2>/dev/null)"; then
        return 1
    fi
    REPLY_VAL="$(printf '%s' "$raw" | tr -d '\r' | tr -d '[:space:]')"
    return 0
}

check_identity() { # $1 serial -> 0 when model AND codename match the whitelist
    local serial="$1"
    ID_MODEL="" ID_CODENAME="" ID_BUILD="" ID_RELEASE=""
    adb_getprop "$serial" ro.product.model             || return 1
    ID_MODEL="$REPLY_VAL"
    adb_getprop "$serial" ro.product.device            || return 1
    ID_CODENAME="$REPLY_VAL"
    adb_getprop "$serial" ro.build.version.incremental || return 1
    ID_BUILD="$REPLY_VAL"
    adb_getprop "$serial" ro.build.version.release     || return 1
    ID_RELEASE="$REPLY_VAL"
    [[ "$ID_MODEL" == "$TARGET_MODEL" && "$ID_CODENAME" == "$TARGET_CODENAME" ]]
}

report_diagnostics() { # informational build / Android version check
    if [[ -n "$ID_BUILD" && "$ID_BUILD" != "$EXPECTED_BUILD" ]]; then
        msg_info "Diagnostic note: build is '$ID_BUILD', expected '$EXPECTED_BUILD'."
    fi
    if [[ -n "$ID_RELEASE" && "$ID_RELEASE" != "$EXPECTED_ANDROID" ]]; then
        msg_info "Diagnostic note: Android version is '$ID_RELEASE', expected '$EXPECTED_ANDROID'."
    fi
}

# =============================================================================
#  Device discovery and verification (spec 4.1 - 4.3)
# =============================================================================
print_no_device_help() {
    cat <<EOF
${C_YELLOW}[!]${C_RESET} No authorized Android device found.

Connect your $TARGET_MARKETING using USB,
enable USB debugging, and try again.

No changes have been made.
EOF
}

print_unauthorized_help() { # $1 serial
    cat <<EOF
${C_YELLOW}[!]${C_RESET} Device detected, but USB debugging authorization is missing. (serial: $1)

Please:
1. Unlock your $TARGET_DISPLAY.
2. Check the USB debugging authorization prompt.
3. Allow the connected Linux computer.
4. Return here and retry.

No changes have been made.
EOF
}

print_offline_help() { # $1 serial
    cat <<EOF
${C_YELLOW}[!]${C_RESET} Device detected, but it is currently offline and unavailable. (serial: $1)

Please:
1. Unlock the phone and check the USB cable / port.
2. Reconnect the device, then retry.

No changes have been made.
EOF
}

print_unsupported_help() { # rest: "serial (model='..' codename='..')" entries
    cat <<EOF
${C_YELLOW}[!]${C_RESET} Unsupported device detected.

$APP_NAME supports only:
Xiaomi $TARGET_MARKETING
Model: $TARGET_MODEL
Codename: $TARGET_CODENAME

The connected device will not be modified.
EOF
    if (( $# > 0 )); then
        printf '\nDetected non-matching authorized device(s):\n'
        printf '  - %s\n' "$@"
    fi
    printf '\nNo changes have been made.\n'
}

choose_from_matched() { # args: matching serials; sets SESSION_SERIAL; -> 0 on selection
    local -a m=("$@")
    msg_warn "Multiple verified $TARGET_DISPLAY devices are connected:"
    local i ser build
    i=1
    for ser in "${m[@]}"; do
        build="unknown"
        if adb_getprop "$ser" ro.build.version.incremental; then
            [[ -n "$REPLY_VAL" ]] && build="$REPLY_VAL"
        fi
        printf '  %d) serial=%s build=%s\n' "$i" "$ser" "$build"
        i=$((i + 1))
    done
    while true; do
        printf 'Select device [1-%d], C to cancel: ' "${#m[@]}"
        local ans=""
        if ! read -r ans; then
            printf '\n'
            return 1
        fi
        if [[ "$ans" =~ ^[0-9]+$ ]] && (( ans >= 1 && ans <= ${#m[@]} )); then
            SESSION_SERIAL="${m[ans - 1]}"
            return 0
        fi
        if [[ "$ans" == "c" || "$ans" == "C" ]]; then
            msg_warn "Cancelled. No changes have been made."
            return 1
        fi
        msg_warn "Invalid selection: '$ans'."
    done
}

find_target_device() { # full discovery; sets SESSION_SERIAL; -> 0 when verified
    require_adb   || return 1
    start_adb_server || return 1

    while true; do
        if ! list_devices; then
            return 1
        fi

        local -a matched=() other=() other_info=() unauth=() offline=() otherstate=()
        local i ser st
        for i in "${!DEV_SERIALS[@]}"; do
            ser="${DEV_SERIALS[$i]}"
            st="${DEV_STATES[$i]}"
            case "$st" in
                device)
                    if check_identity "$ser"; then
                        matched+=("$ser")
                    else
                        other+=("$ser")
                        other_info+=("$ser (model='$ID_MODEL' codename='$ID_CODENAME')")
                    fi
                    ;;
                unauthorized) unauth+=("$ser") ;;
                offline)      offline+=("$ser") ;;
                *)            otherstate+=("$ser") ;;
            esac
        done

        if (( ${#matched[@]} == 1 )); then
            SESSION_SERIAL="${matched[0]}"
            CONN_STATUS="Connected (serial $SESSION_SERIAL)"
            msg_ok "Verified $TARGET_MARKETING: model=$TARGET_MODEL codename=$TARGET_CODENAME serial=$SESSION_SERIAL"
            report_diagnostics
            return 0
        elif (( ${#matched[@]} > 1 )); then
            if choose_from_matched "${matched[@]}"; then
                CONN_STATUS="Connected (serial $SESSION_SERIAL)"
                report_diagnostics
                msg_ok "Verified $TARGET_MARKETING: serial=$SESSION_SERIAL"
                return 0
            fi
            CONN_STATUS="No verified device"
            return 1
        fi

        # No matching device: explain exactly why, then allow retry or cancel.
        if (( ${#unauth[@]} > 0 )); then
            for ser in "${unauth[@]}"; do
                print_unauthorized_help "$ser"
            done
        fi
        if (( ${#offline[@]} > 0 )); then
            for ser in "${offline[@]}"; do
                print_offline_help "$ser"
            done
        fi
        if (( ${#other[@]} > 0 )); then
            print_unsupported_help "${other_info[@]}"
        fi
        if (( ${#otherstate[@]} > 0 )); then
            for ser in "${otherstate[@]}"; do
                msg_warn "Device $ser is in an unusable state and will be ignored."
            done
        fi
        if (( ${#unauth[@]} == 0 && ${#offline[@]} == 0 && ${#other[@]} == 0 && ${#otherstate[@]} == 0 )); then
            print_no_device_help
        fi

        printf '\n[R] Retry discovery, [C] Cancel: '
        local ans=""
        if ! read -r ans; then
            printf '\n'
            msg_warn "Cancelled. No changes have been made."
            return 1
        fi
        case "$ans" in
            r|R) continue ;;
            *)   msg_warn "Cancelled. No changes have been made."
                 CONN_STATUS="No verified device"
                 return 1 ;;
        esac
    done
}

reverify_serial() { # $1 expected serial -> 0 only if that exact device still verifies
    local serial="$1"
    require_adb      || return 1
    start_adb_server || return 1

    if ! list_devices; then
        return 1
    fi

    local found_state="" i
    for i in "${!DEV_SERIALS[@]}"; do
        if [[ "${DEV_SERIALS[$i]}" == "$serial" ]]; then
            found_state="${DEV_STATES[$i]}"
            break
        fi
    done

    case "$found_state" in
        "")
            msg_err "Device with serial '$serial' is no longer connected."
            return 1
            ;;
        device) : ;;
        unauthorized)
            msg_err "Device '$serial' lost USB debugging authorization."
            return 1
            ;;
        offline)
            msg_err "Device '$serial' is offline and cannot be used."
            return 1
            ;;
        *)
            msg_err "Device '$serial' is in state '$found_state' and cannot be used."
            return 1
            ;;
    esac

    if ! check_identity "$serial"; then
        if [[ -z "$ID_MODEL" && -z "$ID_CODENAME" ]]; then
            msg_err "Could not query device properties for serial '$serial'."
        else
            msg_err "Identity verification FAILED for serial '$serial': model='$ID_MODEL' codename='$ID_CODENAME'."
            msg_err "Expected model='$TARGET_MODEL' codename='$TARGET_CODENAME'."
        fi
        msg_warn "No commands will be sent to this or to any other device."
        return 1
    fi
    return 0
}

ensure_device() { # -> 0 when SESSION_SERIAL is set and re-verified just now
    if [[ -z "$SESSION_SERIAL" ]]; then
        if ! find_target_device; then
            return 1
        fi
    fi
    # Spec 4.3: rediscover and re-verify the exact same serial before
    # every modification. Never switch to a different device automatically.
    if ! reverify_serial "$SESSION_SERIAL"; then
        SESSION_SERIAL=""
        CONN_STATUS="No verified device"
        msg_err "Operation aborted. No device was modified."
        return 1
    fi
    CONN_STATUS="Connected (serial $SESSION_SERIAL)"
    return 0
}

# =============================================================================
#  Display profiles (spec 5)
# =============================================================================
dev_shell() { # $1 serial, rest: shell command words
    local s="$1"; shift
    msg_step "\$ adb -s $s shell $*"
    run_with_timeout "$ADB_TIMEOUT" adb -s "$s" shell "$@"
}

step_failed() {
    msg_err "Command failed (exit $?): adb -s \$SERIAL shell $*"
}

run_profile_commands() { # $1 serial, $2 profile -> 0 when every command succeeded
    local s="$1"
    case "$2" in
        gaming)
            dev_shell "$s" settings put system peak_refresh_rate 120.0 \
                || { step_failed "settings put system peak_refresh_rate 120.0"; return 1; }
            dev_shell "$s" settings put system min_refresh_rate 60.0 \
                || { step_failed "settings put system min_refresh_rate 60.0"; return 1; }
            dev_shell "$s" wm size 720x1600 \
                || { step_failed "wm size 720x1600"; return 1; }
            dev_shell "$s" wm density 293 \
                || { step_failed "wm density 293"; return 1; }
            ;;
        normal)
            dev_shell "$s" settings put system peak_refresh_rate 120.0 \
                || { step_failed "settings put system peak_refresh_rate 120.0"; return 1; }
            dev_shell "$s" settings put system min_refresh_rate 120.0 \
                || { step_failed "settings put system min_refresh_rate 120.0"; return 1; }
            dev_shell "$s" settings delete system user_refresh_rate \
                || { step_failed "settings delete system user_refresh_rate"; return 1; }
            dev_shell "$s" wm size reset \
                || { step_failed "wm size reset"; return 1; }
            dev_shell "$s" wm density reset \
                || { step_failed "wm density reset"; return 1; }
            ;;
        *)
            msg_err "Internal error: unknown profile '$2'."
            return 1
            ;;
    esac
    return 0
}

parse_wm() { # $1 serial -> sets WM_*; -> 0 when both queries succeeded
    local s="$1" out
    if ! out="$(run_with_timeout "$ADB_TIMEOUT" adb -s "$s" shell wm size 2>/dev/null | tr -d '\r')"; then
        msg_err "Could not query logical display size."
        return 1
    fi
    WM_PHYS_SIZE="$(sed -n 's/^[[:space:]]*Physical size:[[:space:]]*//p' <<< "$out")"
    WM_OVER_SIZE="$(sed -n 's/^[[:space:]]*Override size:[[:space:]]*//p' <<< "$out")"
    if ! out="$(run_with_timeout "$ADB_TIMEOUT" adb -s "$s" shell wm density 2>/dev/null | tr -d '\r')"; then
        msg_err "Could not query logical display density."
        return 1
    fi
    WM_PHYS_DENSITY="$(sed -n 's/^[[:space:]]*Physical density:[[:space:]]*//p' <<< "$out")"
    WM_OVER_DENSITY="$(sed -n 's/^[[:space:]]*Override density:[[:space:]]*//p' <<< "$out")"
    [[ -n "$WM_PHYS_SIZE" && -n "$WM_PHYS_DENSITY" ]] || {
        msg_err "Unexpected 'wm size' / 'wm density' output; verification cannot continue."
        return 1
    }
    return 0
}

verify_mismatch() { # $1 setting, $2 actual, $3 expected
    msg_err "Read-back mismatch: $1 reads back '$2', expected '$3'."
}

verify_profile() { # $1 serial, $2 profile -> 0 when read-back matches the profile
    local s="$1" profile="$2"

    if ! settings_get "$s" peak_refresh_rate; then
        msg_err "Could not read back peak_refresh_rate."
        return 1
    fi
    RB_PEAK="$REPLY_VAL"
    if ! settings_get "$s" min_refresh_rate; then
        msg_err "Could not read back min_refresh_rate."
        return 1
    fi
    RB_MIN="$REPLY_VAL"
    if ! settings_get "$s" user_refresh_rate; then
        msg_err "Could not read back user_refresh_rate."
        return 1
    fi
    RB_URR="$REPLY_VAL"
    if ! parse_wm "$s"; then
        return 1
    fi

    case "$profile" in
        gaming)
            float_eq "$RB_PEAK" "$GAMING_PEAK" \
                || { verify_mismatch "peak_refresh_rate" "$RB_PEAK" "$GAMING_PEAK"; return 1; }
            float_eq "$RB_MIN" "$GAMING_MIN" \
                || { verify_mismatch "min_refresh_rate" "$RB_MIN" "$GAMING_MIN"; return 1; }
            [[ "$WM_OVER_SIZE" == "$GAMING_SIZE" ]] \
                || { verify_mismatch "override size" "${WM_OVER_SIZE:-none}" "$GAMING_SIZE"; return 1; }
            [[ "$WM_OVER_DENSITY" == "$GAMING_DENSITY" ]] \
                || { verify_mismatch "override density" "${WM_OVER_DENSITY:-none}" "$GAMING_DENSITY"; return 1; }
            ;;
        normal)
            float_eq "$RB_PEAK" "$NORMAL_PEAK" \
                || { verify_mismatch "peak_refresh_rate" "$RB_PEAK" "$NORMAL_PEAK"; return 1; }
            float_eq "$RB_MIN" "$NORMAL_MIN" \
                || { verify_mismatch "min_refresh_rate" "$RB_MIN" "$NORMAL_MIN"; return 1; }
            [[ -z "$RB_URR" || "$RB_URR" == "null" ]] \
                || { verify_mismatch "user_refresh_rate" "$RB_URR" "deleted (null)"; return 1; }
            [[ -z "$WM_OVER_SIZE" ]] \
                || { verify_mismatch "size override" "$WM_OVER_SIZE" "no override (reset)"; return 1; }
            [[ -z "$WM_OVER_DENSITY" ]] \
                || { verify_mismatch "density override" "$WM_OVER_DENSITY" "no override (reset)"; return 1; }
            ;;
        *)
            msg_err "Internal error: unknown profile '$profile'."
            return 1
            ;;
    esac
    return 0
}

show_profile_summary() { # $1 profile (read-back values already captured)
    printf '\n  Read-back verification:\n'
    printf '    peak_refresh_rate : %s\n' "$RB_PEAK"
    printf '    min_refresh_rate  : %s\n' "$RB_MIN"
    if [[ "$1" == "gaming" ]]; then
        printf '    logical size      : %s (physical %s)\n' "$WM_OVER_SIZE" "$WM_PHYS_SIZE"
        printf '    logical density   : %s (physical %s)\n' "$WM_OVER_DENSITY" "$WM_PHYS_DENSITY"
    else
        printf '    user_refresh_rate : %s (deleted)\n' "$RB_URR"
        printf '    logical size      : native %s (override cleared)\n' "$WM_PHYS_SIZE"
        printf '    logical density   : native %s (override cleared)\n' "$WM_PHYS_DENSITY"
    fi
    printf '\n'
}

attempt_rollback() { # $1 attempted profile -> tries to re-apply the recorded profile
    local attempted="$1"
    read_state
    if [[ "$STATE_PROFILE" != "gaming" && "$STATE_PROFILE" != "normal" ]]; then
        msg_info "No previously recorded profile exists to re-apply."
        msg_warn "The phone may currently be in a mixed state; check the display settings manually."
        return 1
    fi
    msg_info "Attempting to re-apply the previously recorded '$STATE_PROFILE' profile..."
    # Only after rediscovering and re-verifying the exact same device.
    if ! reverify_serial "$SESSION_SERIAL"; then
        msg_err "Device is no longer verifiable. Stopped immediately; no further commands sent."
        return 1
    fi
    if run_profile_commands "$SESSION_SERIAL" "$STATE_PROFILE" \
        && verify_profile "$SESSION_SERIAL" "$STATE_PROFILE"
    then
        msg_ok "Previous profile '$STATE_PROFILE' re-applied and verified."
        return 0
    fi
    msg_err "Could not restore the previous profile. Please check the phone manually."
    return 1
}

apply_profile() { # $1 gaming|normal -> 0 when applied, verified and recorded
    local profile="$1"

    if ! ensure_device; then
        return 1
    fi

    msg_info "Applying $profile profile to verified device serial=$SESSION_SERIAL ..."

    if run_profile_commands "$SESSION_SERIAL" "$profile"; then
        if verify_profile "$SESSION_SERIAL" "$profile"; then
            if write_state "$SESSION_SERIAL" "$profile"; then
                show_profile_summary "$profile"
                if [[ "$profile" == "gaming" ]]; then
                    msg_ok "Gaming profile applied and verified."
                else
                    msg_ok "Normal profile applied and verified."
                fi
                if [[ "$profile" == "gaming" ]]; then
                    msg_info "Note: these are Android display preferences only."
                    msg_info "They do not guarantee any specific FPS in Wild Rift or any other game."
                fi
                return 0
            fi
            msg_err "The profile was applied, but the local state file could not be updated: $STATE_FILE"
            return 1
        fi
        msg_err "Read-back verification FAILED. The '$profile' profile is not fully applied."
    else
        msg_err "One or more ADB commands failed while applying the '$profile' profile."
    fi

    msg_warn "The local state file was NOT updated; the last successfully recorded profile is preserved."
    attempt_rollback "$profile"
    return 1
}

# =============================================================================
#  Local state tracking (spec 6) - parsed as plain data, never sourced
# =============================================================================
read_state() {
    STATE_SERIAL="" STATE_MODEL="" STATE_DEVICE="" STATE_PROFILE="" STATE_LAST=""
    [[ -r "$STATE_FILE" ]] || return 1
    local line key val
    while IFS= read -r line || [[ -n "$line" ]]; do
        line="${line%$'\r'}"
        [[ "$line" == *=* ]] || continue
        key="${line%%=*}"
        val="${line#*=}"
        case "$key" in
            serial)
                validate_serial "$val" && STATE_SERIAL="$val"
                ;;
            model)   STATE_MODEL="$val" ;;
            device)  STATE_DEVICE="$val" ;;
            profile)
                [[ "$val" == "gaming" || "$val" == "normal" ]] && STATE_PROFILE="$val"
                ;;
            last_success) STATE_LAST="$val" ;;
        esac
    done < "$STATE_FILE"
    return 0
}

write_state() { # $1 serial, $2 profile -> 0 when atomically written
    local serial="$1" profile="$2" tmp
    if ! mkdir -p -- "$STATE_DIR"; then
        msg_err "Cannot create state directory: $STATE_DIR"
        return 1
    fi
    chmod 700 -- "$STATE_DIR" 2>/dev/null
    if ! tmp="$(mktemp "$STATE_DIR/.state.XXXXXX")"; then
        msg_err "Cannot create a temporary state file in $STATE_DIR"
        return 1
    fi
    {
        printf 'serial=%s\n' "$serial"
        printf 'model=%s\n' "$TARGET_MODEL"
        printf 'device=%s\n' "$TARGET_CODENAME"
        printf 'profile=%s\n' "$profile"
        printf 'last_success=%s\n' "$(now_stamp)"
    } > "$tmp"
    chmod 600 -- "$tmp"
    if ! mv -f -- "$tmp" "$STATE_FILE"; then
        rm -f -- "$tmp"
        msg_err "Cannot update state file: $STATE_FILE"
        return 1
    fi
    return 0
}

# =============================================================================
#  Install (spec 7, 8)
# =============================================================================
resolve_script_source() { # -> prints the absolute path of the running script
    local s="$0"
    if command -v readlink >/dev/null 2>&1; then
        s="$(readlink -f -- "$0" 2>/dev/null)" || s="$0"
    fi
    if [[ ! -r "$s" ]]; then
        msg_err "Cannot read the running script ('$0'); install aborted."
        return 1
    fi
    if ! is_our_script "$s"; then
        msg_err "The running file does not look like $APP_NAME ('$s'); install aborted."
        return 1
    fi
    printf '%s' "$s"
}

pick_system_icon() { # -> prints an existing system icon name (never creates assets)
    local -a candidates=("$PREFERRED_ICON" "joystick" "gamepad" "applications-games")
    local -a roots=()
    roots+=("${XDG_DATA_HOME:-$HOME/.local/share}/icons")
    roots+=("${XDG_DATA_HOME:-$HOME/.local/share}/pixmaps")
    local -a ddirs=()
    local IFS=':'
    read -r -a ddirs <<< "${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
    local base found="" candidate dir probe
    for base in "${ddirs[@]}"; do
        [[ -n "$base" ]] || continue
        roots+=("$base/icons" "$base/pixmaps")
    done
    for candidate in "${candidates[@]}"; do
        for dir in "${roots[@]}"; do
            [[ -d "$dir" ]] || continue
            probe="$(find "$dir" -maxdepth 4 -name "$candidate.*" -print -quit 2>/dev/null)"
            if [[ -n "$probe" ]]; then
                found="$candidate"
                break 2
            fi
        done
    done
    if [[ -z "$found" ]]; then
        found="application-x-executable"   # generic system application icon
    fi
    printf '%s' "$found"
}

is_usable_dir() {
    [[ -n "${1:-}" && "$1" == /* && -d "$1" && "$1" != "/nonexistent" ]]
}

detect_desktop_dir() { # sets DESKTOP_DIR; -> 0 when found
    DESKTOP_DIR=""
    local d="" cfg line v

    if command -v xdg-user-dir >/dev/null 2>&1; then
        d="$(xdg-user-dir DESKTOP 2>/dev/null | head -n 1)"
        d="${d%$'\r'}"
        if is_usable_dir "$d"; then
            DESKTOP_DIR="$d"
            return 0
        fi
        msg_info "xdg-user-dir did not return a usable Desktop directory; trying ~/.config/user-dirs.dirs"
    fi

    cfg="$HOME/.config/user-dirs.dirs"
    if [[ -r "$cfg" ]]; then
        while IFS= read -r line || [[ -n "$line" ]]; do
            line="${line%$'\r'}"
            line="${line%%#*}"
            [[ "$line" =~ ^[[:space:]]*XDG_DESKTOP_DIR= ]] || continue
            v="${line#*=}"
            v="${v#\"}"; v="${v%\"}"
            v="${v#\'}"; v="${v%\'}"
            case "$v" in
                '$HOME/'*) v="$HOME/${v#'$HOME/'}" ;;
                '$HOME')   v="$HOME" ;;
                '~/'*)     v="$HOME/${v#'~/'}" ;;
                '~')       v="$HOME" ;;
            esac
            if is_usable_dir "$v"; then
                DESKTOP_DIR="$v"
                return 0
            fi
        done < "$cfg"
    fi
    return 1
}

write_desktop_file() { # $1 destination path -> 0 when written atomically
    local dest="$1" tmp
    tmp="$(mktemp "$TMP_WORKDIR/desktop.XXXXXX")" || return 1
    cat > "$tmp" <<EOF
[Desktop Entry]
Version=1.0
Type=Application
Name=Wild Rift Tuner
Comment=ADB Gaming Profile Manager for Redmi Note 13 4G
Exec="${INSTALL_BIN}"
Icon=${ICON_NAME}
Terminal=true
Categories=Game;Utility;
StartupNotify=false
${DESKTOP_MARKER}
EOF
    chmod 644 -- "$tmp"
    if ! mv -f -- "$tmp" "$dest"; then
        rm -f -- "$tmp"
        return 1
    fi
    return 0
}

write_manifest() { # -> 0 when written
    local tmp
    if ! mkdir -p -- "$STATE_DIR"; then
        return 1
    fi
    chmod 700 -- "$STATE_DIR" 2>/dev/null
    tmp="$(mktemp "$TMP_WORKDIR/manifest.XXXXXX")" || return 1
    {
        printf 'bin=%s\n' "$INSTALL_BIN"
        printf 'app_desktop=%s\n' "$APP_DESKTOP_FILE"
        printf 'desktop_shortcut=%s\n' "${DESKTOP_SHORTCUT:-}"
        printf 'desktop_dir=%s\n' "${DESKTOP_DIR:-}"
        printf 'icon=%s\n' "$ICON_NAME"
        printf 'installed_at=%s\n' "$(now_stamp)"
    } > "$tmp"
    chmod 600 -- "$tmp"
    if ! mv -f -- "$tmp" "$MANIFEST_FILE"; then
        rm -f -- "$tmp"
        return 1
    fi
    return 0
}

read_manifest() {
    MAN_BIN="" MAN_APP_DESKTOP="" MAN_SHORTCUT="" MAN_DESKTOP_DIR=""
    [[ -r "$MANIFEST_FILE" ]] || return 1
    local line key val
    while IFS= read -r line || [[ -n "$line" ]]; do
        line="${line%$'\r'}"
        [[ "$line" == *=* ]] || continue
        key="${line%%=*}"
        val="${line#*=}"
        case "$key" in
            bin)             validate_serial_free_path "$val" && MAN_BIN="$val" ;;
            app_desktop)     validate_serial_free_path "$val" && MAN_APP_DESKTOP="$val" ;;
            desktop_shortcut) validate_serial_free_path "$val" && MAN_SHORTCUT="$val" ;;
            desktop_dir)     validate_serial_free_path "$val" && MAN_DESKTOP_DIR="$val" ;;
        esac
    done < "$MANIFEST_FILE"
    return 0
}

validate_serial_free_path() { # plain-data validation: absolute path under $HOME
    [[ -n "${1:-}" && "$1" == "$HOME"/* ]]
}

do_install() {
    section "Install $APP_NAME for this user"

    local src
    if ! src="$(resolve_script_source)"; then
        return 1
    fi

    ICON_NAME="$(pick_system_icon)"
    msg_info "Using existing system icon: $ICON_NAME (no custom icon files are created)."

    # ---- conflict pre-checks: nothing is modified if a foreign file blocks us
    if [[ -e "$INSTALL_BIN" ]] && ! is_our_script "$INSTALL_BIN"; then
        msg_err "Conflict: '$INSTALL_BIN' already exists and was not created by $APP_NAME."
        msg_warn "The existing file is preserved. Move or remove it, then run Install again."
        return 1
    fi
    if [[ -e "$APP_DESKTOP_FILE" ]] && ! is_our_desktop_file "$APP_DESKTOP_FILE"; then
        msg_err "Conflict: '$APP_DESKTOP_FILE' already exists and was not created by $APP_NAME."
        msg_warn "The existing file is preserved. Move or remove it, then run Install again."
        return 1
    fi

    detect_desktop_dir || DESKTOP_DIR=""
    if [[ -n "$DESKTOP_DIR" ]]; then
        DESKTOP_SHORTCUT="$DESKTOP_DIR/$DESKTOP_SHORTCUT_NAME"
        if [[ -e "$DESKTOP_SHORTCUT" ]] && ! is_our_desktop_file "$DESKTOP_SHORTCUT"; then
            msg_err "Conflict: '$DESKTOP_SHORTCUT' already exists and was not created by $APP_NAME."
            msg_warn "The existing file is preserved. Move or remove it, then run Install again."
            return 1
        fi
    else
        DESKTOP_SHORTCUT=""
        msg_warn "The Desktop directory could not be detected; no Desktop shortcut will be created."
        msg_warn "The application menu entry will still be installed."
    fi

    # ---- 1. program copy
    if ! mkdir -p -- "$HOME/.local/bin"; then
        msg_err "Cannot create $HOME/.local/bin"
        return 1
    fi
    local src_resolved bin_resolved
    src_resolved="$(readlink -f -- "$src" 2>/dev/null)" || src_resolved="$src"
    bin_resolved="$(readlink -f -- "$INSTALL_BIN" 2>/dev/null)" || bin_resolved="$INSTALL_BIN"
    if [[ -e "$INSTALL_BIN" && "$src_resolved" == "$bin_resolved" ]]; then
        msg_info "The running script is already the installed program; refreshing permissions only."
    else
        if [[ -e "$INSTALL_BIN" ]]; then
            msg_info "Replacing previous installation at $INSTALL_BIN"
        fi
        if ! cp -- "$src" "$INSTALL_BIN"; then
            msg_err "Copy to $INSTALL_BIN failed."
            return 1
        fi
    fi
    chmod 755 -- "$INSTALL_BIN" || { msg_err "chmod failed for $INSTALL_BIN"; return 1; }
    msg_ok "Installed program: $INSTALL_BIN"

    # ---- 2. application menu entry
    if ! mkdir -p -- "$APP_DIR"; then
        msg_err "Cannot create $APP_DIR"
        return 1
    fi
    if ! write_desktop_file "$APP_DESKTOP_FILE"; then
        msg_err "Cannot write $APP_DESKTOP_FILE"
        return 1
    fi
    msg_ok "Application menu entry: $APP_DESKTOP_FILE"

    # ---- 3. Desktop shortcut (only when a Desktop directory was detected)
    if [[ -n "$DESKTOP_SHORTCUT" ]]; then
        if ! write_desktop_file "$DESKTOP_SHORTCUT"; then
            msg_err "Cannot write $DESKTOP_SHORTCUT"
            return 1
        fi
        chmod 755 -- "$DESKTOP_SHORTCUT"
        msg_ok "Desktop shortcut: $DESKTOP_SHORTCUT"
    fi

    # ---- 4. installation metadata (drives safe Remove decisions)
    if write_manifest; then
        msg_ok "Installation metadata: $MANIFEST_FILE"
    else
        msg_warn "Could not write the installation manifest; Remove will rely on ownership markers."
    fi

    if command -v update-desktop-database >/dev/null 2>&1; then
        update-desktop-database "$APP_DIR" >/dev/null 2>&1 || true
    fi

    printf '\n'
    msg_ok "Installation complete. Start the app from your application menu or run: $INSTALL_BIN"
    return 0
}

# =============================================================================
#  Remove (spec 9)
# =============================================================================
remove_owned_file() { # $1 path, $2 label; deletes only files carrying our marker
    local path="$1" label="$2"
    if [[ ! -e "$path" && ! -L "$path" ]]; then
        msg_info "Not present (nothing to remove): $path"
        return 0
    fi
    if is_our_script "$path" || is_our_desktop_file "$path"; then
        if rm -f -- "$path"; then
            msg_ok "Removed $label: $path"
        else
            msg_err "Failed to remove $label: $path"
            return 1
        fi
    else
        msg_warn "PRESERVED (exists but is not owned by $APP_NAME): $path"
    fi
    return 0
}

do_remove() {
    section "Remove $APP_NAME"

    read_state
    local device_needed=0

    case "$STATE_PROFILE" in
        gaming)
            device_needed=1
            msg_warn "The last successfully recorded profile is 'gaming'."
            msg_info "The phone must be restored to the Normal profile before uninstalling."
            ;;
        normal)
            msg_info "Last recorded profile is 'normal'."
            msg_info "The phone does not need to be connected; no device commands will be sent."
            ;;
        *)
            msg_warn "No valid state file was found; the last applied profile is unknown."
            msg_info "If the phone may still be in the Gaming profile, connect it and apply"
            msg_info "the Normal profile (menu option 2) before removing. Removing now only"
            msg_info "deletes this application's own files and never touches the phone."
            ;;
    esac

    # Re-detect the Desktop directory with the same procedure used at install
    # time; additionally consult the installation manifest as a backup source.
    local detected=0
    if detect_desktop_dir; then
        detected=1
    fi
    read_manifest || true

    local -a shortcut_candidates=()
    if (( detected )); then
        shortcut_candidates+=("$DESKTOP_DIR/$DESKTOP_SHORTCUT_NAME")
    fi
    if [[ -n "$MAN_DESKTOP_DIR" ]]; then
        shortcut_candidates+=("$MAN_DESKTOP_DIR/$DESKTOP_SHORTCUT_NAME")
    fi
    if [[ -n "$MAN_SHORTCUT" ]]; then
        shortcut_candidates+=("$MAN_SHORTCUT")
    fi
    # de-duplicate candidates while preserving order
    local -a unique=()
    local c seen
    for c in "${shortcut_candidates[@]}"; do
        seen=0
        for seen in "${unique[@]}"; do
            [[ "$seen" == "$c" ]] && { seen=1; break; }
        done
        (( seen )) || unique+=("$c")
    done

    printf '\nFiles that will be removed (application-owned files only):\n'
    printf '  - %s\n' "$INSTALL_BIN"
    printf '  - %s\n' "$APP_DESKTOP_FILE"
    if (( ${#unique[@]} > 0 )); then
        printf '  - %s (Desktop shortcut)\n' "${unique[@]}"
    fi
    printf '  - %s (state directory)\n' "$STATE_DIR"

    printf '\nProceed with uninstall? [y/N]: '
    local ans=""
    if ! read -r ans; then ans=""; fi
    if [[ "$ans" != "y" && "$ans" != "Y" ]]; then
        msg_warn "Uninstall cancelled. Nothing was removed and no device was touched."
        return 1
    fi

    if (( device_needed )); then
        # Restore Normal on the recorded phone BEFORE removing anything.
        if [[ -z "$STATE_SERIAL" ]]; then
            msg_err "The recorded device serial is missing or invalid; the phone cannot be verified."
            msg_err "Refusing to uninstall: the phone may still be in the Gaming profile."
            msg_info "Reconnect and authorize the $TARGET_MARKETING, then try Remove again."
            return 1
        fi
        SESSION_SERIAL="$STATE_SERIAL"
        msg_info "Step 1/2: restoring the Normal profile on serial=$SESSION_SERIAL ..."
        if ! apply_profile normal; then
            msg_err "The Normal profile was NOT applied and verified."
            msg_err "Refusing to uninstall: the phone may still be in the Gaming profile."
            msg_err "Uninstall aborted; nothing was removed. No changes have been made."
            msg_info "Reconnect and authorize the $TARGET_DISPLAY, then run Remove again."
            return 1
        fi
        msg_info "Step 2/2: removing application files..."
    else
        msg_info "No device operation is required for this uninstall."
    fi

    printf '\n'
    remove_owned_file "$INSTALL_BIN" "installed program"
    remove_owned_file "$APP_DESKTOP_FILE" "application menu entry"
    local sc
    for sc in "${unique[@]}"; do
        remove_owned_file "$sc" "desktop shortcut"
    done

    if [[ -d "$STATE_DIR" ]]; then
        if rm -rf -- "$STATE_DIR"; then
            msg_ok "Removed state directory: $STATE_DIR"
        else
            msg_err "Could not remove state directory: $STATE_DIR"
        fi
    else
        msg_info "Not present (nothing to remove): $STATE_DIR"
    fi

    printf '\n'
    msg_ok "Uninstall finished."
    msg_info "Your original downloaded script copy was not removed."
    return 0
}

# =============================================================================
#  Menu (spec 3)
# =============================================================================
show_menu() {
    printf '\n'
    hr_heavy
    printf '%s           WILD RIFT TUNER%s\n' "$C_BOLD" "$C_RESET"
    hr_heavy
    printf '\n  Target: %s\n' "$TARGET_DISPLAY"
    printf '  Connection: %s\n' "$CONN_STATUS"
    printf '\n'
    hr
    printf '  1. Gaming\n'
    printf '  2. Normal\n'
    printf '  3. Install\n'
    printf '  4. Remove\n'
    printf '\n'
    printf '  0. Exit\n'
    hr
    printf '\n'
}

op_gaming() {
    section "Apply Gaming profile"
    apply_profile gaming
    pause_prompt
}

op_normal() {
    section "Apply Normal profile"
    apply_profile normal
    pause_prompt
}

op_install() {
    do_install
    pause_prompt
}

op_remove() {
    do_remove
    pause_prompt
}

main_loop() {
    local choice
    while true; do
        show_menu
        printf 'Select an option: '
        if ! read -r choice; then
            printf '\n'
            break
        fi
        case "$choice" in
            1) op_gaming ;;
            2) op_normal ;;
            3) op_install ;;
            4) op_remove ;;
            0)
                msg_info "Goodbye."
                break
                ;;
            "")
                ;;
            *)
                msg_warn "Invalid option: '$choice'. Please enter 1, 2, 3, 4 or 0."
                ;;
        esac
    done
}

main() {
    if (( $# > 0 )); then
        usage
        exit 2
    fi
    if (( EUID == 0 )); then
        printf '%s[!]%s Running as root is neither required nor recommended; user files would be created under /root.\n' "$C_YELLOW" "$C_RESET"
    fi
    setup_runtime
    main_loop
    exit 0
}

main "$@"
