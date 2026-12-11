--[[
Copyright: Ajatt-Tools and contributors; https://github.com/Ajatt-Tools
License: GNU GPL, version 3 or later; http://www.gnu.org/licenses/gpl.html

Standalone test setup for mpvacious.
Provides minimal stubs for the mp.* API so tests can run without mpv.
]]

-- Setup package.path to resolve requires from mpvacious/
package.path = "mpvacious/?.lua;" .. package.path

------------------------------------------------------------
-- Minimal pure-Lua JSON encoder
-- Handles: nil, bool, number, string, arrays, dicts.
-- Keys are sorted alphabetically to match mpv's format_json.
------------------------------------------------------------

local function json_escape_string(s)
    local replacements = {
        ['"'] = '\\"',
        ["\\"] = "\\\\",
        ["\n"] = "\\n",
        ["\r"] = "\\r",
        ["\t"] = "\\t",
    }
    return '"' .. s:gsub('["\\\n\r\t]', replacements) .. '"'
end

local function is_array(t)
    local n = #t
    for k, _ in pairs(t) do
        if type(k) ~= "number" or k < 1 or k > n or k ~= math.floor(k) then
            return false
        end
    end
    return true
end

local function sort_key_by_string_value(first, second)
    return tostring(first) < tostring(second)
end

local function format_json(value)
    local t = type(value)
    if value == nil then
        return "null"
    elseif t == "boolean" then
        return value and "true" or "false"
    elseif t == "number" then
        if value ~= value then
            return "null" -- NaN
        end
        if value == math.huge then
            return "null"
        end
        if value == -math.huge then
            return "null"
        end
        -- Format integers without decimal point
        if value == math.floor(value) and math.abs(value) < 1e15 then
            return string.format("%d", value)
        end
        return tostring(value)
    elseif t == "string" then
        return json_escape_string(value)
    elseif t == "table" then
        if next(value) == nil then
            -- mpv's format_json treats empty tables as empty arrays.
            return "[]"
        end
        if is_array(value) then
            local parts = {}
            for i = 1, #value do
                parts[i] = format_json(value[i])
            end
            return "[" .. table.concat(parts, ",") .. "]"
        else
            -- Sort keys alphabetically for deterministic output.
            local keys = {}
            for k in pairs(value) do
                keys[#keys + 1] = k
            end
            table.sort(keys, sort_key_by_string_value)
            local parts = {}
            for _, k in ipairs(keys) do
                parts[#parts + 1] = json_escape_string(tostring(k)) .. ":" .. format_json(value[k])
            end
            return "{" .. table.concat(parts, ",") .. "}"
        end
    else
        error("format_json: unsupported type: " .. t)
    end
end

------------------------------------------------------------
-- mp.* stubs
------------------------------------------------------------

local function noop()
    return
end

local function return_nil()
    return nil
end

local function return_default(_, default)
    return default
end

--- Return the installed script path that mpv would report for the test config directory.
local function get_script_directory()
    local config_dir = os.getenv("MPV_CONFIG_DIR") or ((os.getenv("HOME") or "~") .. "/.config/mpv")
    return config_dir .. "/scripts/mpvacious"
end

local function create_osd_overlay()
    return { update = noop, remove = noop }
end

local function command_native()
    return { status = 0, stdout = "", stderr = "" }
end

local function log_msg(level, ...)
    print(string.format("[%s]", level), ...)
end

local function log_warn(...)
    log_msg("warn", ...)
end

local function log_error(...)
    log_msg("error", ...)
end

local function log_fatal(...)
    log_msg("fatal", ...)
end

local function join_path(first, second)
    if first == "" then
        return second
    end
    if first:sub(-1) == "/" then
        return first .. second
    end
    return first .. "/" .. second
end

local function split_path(path)
    local dir, file = path:match("^(.*/)(.*)")
    if dir then
        return dir, file
    end
    return "", path
end

--- Return an inert cancellable timer for standalone confirmation construction.
local function make_inert_timer()
    return { kill = noop }
end

--- Return a standalone timeout timer without invoking `callback` after `seconds`.
local function add_timeout(seconds, callback)
    return make_inert_timer()
end

local notification_calls = { logs = {}, osd = {} }

--- Record canonical log dispatch without printing expected test notifications.
local function record_notification_test_log(level, message)
    table.insert(notification_calls.logs, { level, message })
end

--- Record notification text and duration without rendering an OSD.
local function record_notification_test_osd(message, duration)
    table.insert(notification_calls.osd, { message, duration })
end

--- Supply distinct track delays for tests that use mpv's default property reader.
local function get_native_test_property(name)
    local delays = { ["sub-delay"] = 1.5, ["secondary-sub-delay"] = -1, ["audio-delay"] = 0.5 }
    return delays[name]
end

local mp_stub = {
    get_property = return_nil,
    get_property_number = return_default,
    get_property_native = get_native_test_property,
    set_property = noop,
    set_property_bool = noop,
    set_property_native = noop,
    get_script_directory = get_script_directory,
    register_event = noop,
    register_script_message = noop,
    observe_property = noop,
    unobserve_property = noop,
    add_key_binding = noop,
    add_forced_key_binding = noop,
    remove_key_binding = noop,
    create_osd_overlay = create_osd_overlay,
    osd_message = record_notification_test_osd,
    command_native = command_native,
    command_native_async = noop,
    commandv = noop,
    add_timeout = add_timeout,
}

local mp_msg_stub = {
    log = record_notification_test_log,
    info = noop,
    warn = log_warn,
    error = log_error,
    fatal = log_fatal,
    trace = noop,
    debug = noop,
    verbose = noop,
}
-- Encoder codec detection uses mp.msg directly when the module is loaded.
mp_stub.msg = mp_msg_stub

local mp_utils_stub = {
    format_json = format_json,
    parse_json = return_nil,
    join_path = join_path,
    split_path = split_path,
    file_info = return_nil,
}

local mp_options_stub = {
    read_options = noop,
}

local mp_input_stub = {
    select = noop,
    terminate = noop,
}

-- Register stubs before any mpvacious module is required.
package.loaded["mp"] = mp_stub
package.loaded["mp.msg"] = mp_msg_stub
package.loaded["mp.utils"] = mp_utils_stub
package.loaded["mp.options"] = mp_options_stub
package.loaded["mp.input"] = mp_input_stub

-- Standalone-only recording is inspected without replacing shared API functions in tests.
return { notification_calls = notification_calls }
