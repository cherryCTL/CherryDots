-- ============================================================
-- ASYNC COMMAND BRIDGE
-- Runs trusted system commands outside Hyprland's Lua event loop.
-- Output/status are exchanged through short-lived private temp files;
-- polling is bounded and exists only while a command is in flight.
-- ============================================================

local M = {}

local active = {}
local unloaded = false

local DEFAULT_INTERVAL_MS = 100
local DEFAULT_TIMEOUT_MS = 2000
local MAX_OUTPUT_BYTES = 4096

local function bounded_integer(value, default, minimum, maximum)
    local number = tonumber(value)
    if not number or number ~= number or number == math.huge or number == -math.huge then
        number = default
    end
    number = math.floor(number)
    return math.max(minimum, math.min(maximum, number))
end

local function shell_quote(value)
    return "'" .. tostring(value):gsub("'", "'\\''") .. "'"
end

local function remove_file(path)
    if type(path) == "string" and path ~= "" then
        pcall(os.remove, path)
    end
end

local function disable_timer(timer)
    if timer then
        pcall(function() timer:set_enabled(false) end)
    end
end

local function read_limited(path, limit)
    local file = io.open(path, "rb")
    if not file then return nil, "not-ready" end

    local ok, content = pcall(file.read, file, limit + 1)
    pcall(file.close, file)
    if not ok then return nil, tostring(content) end
    if type(content) ~= "string" then return "" end
    if #content > limit then
        return nil, "command output exceeded " .. tostring(limit) .. " bytes"
    end
    return content
end

local function cleanup_request(request, keep_files)
    if not request or request.finished then return end
    request.finished = true
    disable_timer(request.timer)
    request.timer = nil
    active[request] = nil
    if not keep_files then
        remove_file(request.output_path)
        remove_file(request.status_path)
        remove_file(request.cancel_path)
    end
end

local function cancel_request_files(request)
    -- If the child has already published its status, it has finished and the
    -- parent can remove the files immediately. Otherwise leave a cancellation
    -- marker for the short-lived wrapper to clean after its bounded command exits.
    local status_file = io.open(request.status_path, "rb")
    if status_file then
        pcall(status_file.close, status_file)
        remove_file(request.output_path)
        remove_file(request.status_path)
        remove_file(request.cancel_path)
        return
    end

    local marker = io.open(request.cancel_path, "wb")
    if marker then
        pcall(marker.close, marker)

        -- Close the check/create race with the child wrapper. It may have
        -- published its status and performed its final cancellation check
        -- immediately after our first status check but before the marker was
        -- created. In that interleaving the child is already gone and cannot
        -- remove the marker or its result files, so check once more here.
        local late_status_file = io.open(request.status_path, "rb")
        if late_status_file then
            pcall(late_status_file.close, late_status_file)
            remove_file(request.output_path)
            remove_file(request.status_path)
            remove_file(request.cancel_path)
        end
        return
    end

    -- Best-effort fallback if the runtime directory is not writable.
    remove_file(request.output_path)
    remove_file(request.status_path)
    remove_file(request.cancel_path)
end

local function finish(request, result, keep_child_files)
    if not request or request.finished then return end
    local callback = request.callback
    if keep_child_files then
        -- A timed-out child may still be exiting. Leave a cancellation marker
        -- so the wrapper removes its own temp files after the bounded command
        -- returns; deleting them here could let the child recreate orphan files.
        cancel_request_files(request)
        cleanup_request(request, true)
    else
        cleanup_request(request)
    end
    request.callback = nil

    if callback and not unloaded then
        local ok, err = pcall(callback, result)
        if not ok and type(hl.print) == "function" then
            pcall(hl.print, "[HyprDots] async command callback failed:", tostring(err))
        end
    end
end

local function poll_request(request)
    if request.finished or unloaded then return end

    local status_text = read_limited(request.status_path, 32)
    if status_text ~= nil then
        local status = tonumber(status_text:match("^%s*(%d+)%s*$"))
        if not status or status < 0 or status > 255 then
            -- The status file can briefly exist between shell redirection and
            -- printf. Treat an incomplete write as not-ready, not as failure.
            request.attempts = request.attempts + 1
            if request.attempts >= request.max_attempts then
                finish(request, {
                    ok = false,
                    error = "command returned an invalid status file",
                    output = "",
                })
            end
            return
        end

        local output, output_error = read_limited(request.output_path, request.max_output_bytes)
        if output == nil then
            finish(request, {
                ok = false,
                error = output_error or "could not read command output",
                exit_code = status,
                output = "",
            })
            return
        end

        local result = {
            ok = status == 0,
            exit_code = status,
            output = output,
        }
        if status ~= 0 then
            result.error = "command exited with status " .. tostring(status)
        end
        finish(request, result)
        return
    end

    request.attempts = request.attempts + 1
    if request.attempts >= request.max_attempts then
        finish(request, {
            ok = false,
            error = "command timed out after " .. tostring(request.timeout_ms) .. " ms",
            output = "",
            timed_out = true,
        }, true)
    end
end

--- Runs a trusted, internally-authored command asynchronously.
--- User-controlled strings must never be concatenated into `command`.
--- callback receives { ok, output, exit_code, error, timed_out? } exactly once.
function M.run(command, callback, options)
    if unloaded then return false, "async command module is shutting down" end
    if type(command) ~= "string" or command:match("%S") == nil then
        return false, "command must be a non-empty string"
    end
    if type(callback) ~= "function" then
        return false, "callback must be a function"
    end
    if type(hl.exec_cmd) ~= "function" or type(hl.timer) ~= "function" then
        return false, "Hyprland async command/timer APIs are unavailable"
    end

    options = type(options) == "table" and options or {}
    local interval_ms = bounded_integer(options.interval_ms, DEFAULT_INTERVAL_MS, 10, 1000)
    local timeout_ms = bounded_integer(options.timeout_ms, DEFAULT_TIMEOUT_MS, interval_ms, 10000)
    local max_attempts = math.max(1, math.ceil(timeout_ms / interval_ms))
    local max_output_bytes = bounded_integer(options.max_output_bytes, MAX_OUTPUT_BYTES, 1, 65536)

    local temp_base_ok, temp_base = pcall(os.tmpname)
    if not temp_base_ok or type(temp_base) ~= "string" or temp_base == "" then
        return false, "could not allocate a temporary command result path"
    end
    remove_file(temp_base)

    local request = {
        callback = callback,
        output_path = temp_base .. ".out",
        status_path = temp_base .. ".status",
        cancel_path = temp_base .. ".cancel",
        timeout_ms = timeout_ms,
        max_attempts = max_attempts,
        max_output_bytes = max_output_bytes,
        attempts = 0,
        finished = false,
    }

    remove_file(request.output_path)
    remove_file(request.status_path)
    remove_file(request.cancel_path)

    -- Keep shell work outside the compositor thread. Commands passed here are
    -- fixed internal commands with validated numeric/profile arguments only.
    local output_path = shell_quote(request.output_path)
    local status_path = shell_quote(request.status_path)
    local cancel_path = shell_quote(request.cancel_path)
    local cleanup_paths = "rm -f -- " .. output_path .. " " .. status_path .. " " .. cancel_path
    local wrapped_command = "umask 077; ( " .. command .. " ) > "
        .. output_path
        .. " 2>&1; _hypr_dots_status=$?; "
        .. "if [ -e " .. cancel_path .. " ]; then " .. cleanup_paths
        .. "; else printf '%s\\n' \"$_hypr_dots_status\" > " .. status_path
        .. "; if [ -e " .. cancel_path .. " ]; then " .. cleanup_paths .. "; fi; fi"

    local timer_ok, timer_or_error = pcall(hl.timer, function()
        poll_request(request)
    end, { timeout = interval_ms, type = "repeat" })

    if not timer_ok or not timer_or_error then
        remove_file(request.output_path)
        remove_file(request.status_path)
        local reason = timer_ok and "timer creation returned no handle" or tostring(timer_or_error)
        return false, reason
    end

    request.timer = timer_or_error
    -- Create then disable the timer before dispatch. Lua runs synchronously
    -- until this function returns, so no poll can occur before exec_cmd starts.
    disable_timer(request.timer)

    local dispatch_ok, dispatch_result = pcall(hl.exec_cmd, wrapped_command)
    if not dispatch_ok or dispatch_result == false then
        cleanup_request(request)
        local reason = dispatch_ok and "Hyprland refused to dispatch the command" or tostring(dispatch_result)
        return false, reason
    end

    active[request] = true
    local enable_ok, enable_result = pcall(function()
        request.timer:set_enabled(true)
    end)
    if not enable_ok or enable_result == false then
        M.cancel(request)
        return false, "could not enable command polling timer"
    end

    return true, request
end

function M.cancel(request)
    if not request or request.finished then return false end
    cancel_request_files(request)
    cleanup_request(request, true)
    request.callback = nil
    return true
end

function M.cleanup()
    if unloaded then return end
    unloaded = true

    -- M.cancel removes entries from active. Snapshot keys before mutation so
    -- every in-flight request is cancelled deterministically across Lua
    -- implementations and future changes to the cleanup routine.
    local pending = {}
    for request in pairs(active) do
        pending[#pending + 1] = request
    end
    for _, request in ipairs(pending) do
        M.cancel(request)
    end
end

if type(hl.on) == "function" then
    hl.on("config.unload", M.cleanup)
end

return M
