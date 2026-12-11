--[[
Copyright: Ajatt-Tools and contributors; https://github.com/Ajatt-Tools
License: GNU GPL, version 3 or later; http://www.gnu.org/licenses/gpl.html

Observer waits for subtitles to appear on the screen and adds them to a list.
]]

local h = require("helpers")
local utf8 = require("utils.utf8")
local timings = require("utils.timings")
local sub_list = require("subtitles.sub_list")
local subtitle = require("subtitles.subtitle")
local mp = require("mp")
local platform = require("platform.init")
local new_autoclip_method_selector = require("subtitles.autoclip_methods")
local custom_subtitle_filter = h.maybe_require("custom_subtitle_filter")

------------------------------------------------------------
--- Private

local function on_external_finish(success, result, error)
    if success ~= true or error ~= nil then
        h.notify("Command failed: " .. table.concat(result))
    end
end

local function external_command_args(cur_lines, autoclip_custom_args)
    local args = {}

    -- Append a trailing space to ensure the last argument is captured by the %s+ pattern.
    local config_str = autoclip_custom_args .. " "

    -- PATTERN EXPLANATION: [=[(["']?)(.-)%1%s+]=]
    -- 1. (["']?)  : Capture group 1. Matches an optional single or double quote.
    -- 2. (.-)     : Capture group 2. Non-greedy match of any character (the actual content).
    -- 3. %1       : Back-reference. Ensures the closing quote matches the opening quote.
    -- 4. %s+      : Matches one or more trailing whitespace characters to delimit arguments.
    local pattern = [=[(["']?)(.-)%1%s+]=]

    for _, arg in config_str:gmatch(pattern) do
        if arg ~= "" then
            if arg == "%MPV_PRIMARY%" then
                arg = cur_lines.primary
            elseif arg == "%MPV_SECONDARY%" then
                arg = cur_lines.secondary
            end

            table.insert(args, arg)
        end
    end

    return args
end

--- Read the visible subtitle only if the track has no recorded text.
--- Return nil if that fallback property is unavailable.
local function recorded_or_visible_text(dialogs, mp_api, property)
    local text = dialogs.get_text()
    if h.is_empty(text) then
        return mp_api.get_property(property)
    end
    return text
end

--- Prefer recorded text on each track, falling back to the visible subtitle.
--- Return nil if neither source has primary text. Prepare clipboard text only when requested.
local function make_current_subtitle_lines(dependencies)
    local mp_api = dependencies.mp or mp
    local primary = recorded_or_visible_text(dependencies.dialogs, mp_api, "sub-text")
    if h.is_empty(primary) then
        return nil
    end

    local secondary = recorded_or_visible_text(dependencies.secondary_dialogs, mp_api, "secondary-sub-text") or ""

    return {
        get_prepared = function()
            return {
                primary = dependencies.clipboard_preparer(primary),
                secondary = secondary,
            }
        end,
        raw = {
            primary = primary,
            secondary = secondary,
        },
    }
end

------------------------------------------------------------
--- Custom subtitle filter method

local function apply_custom_subtitle_filter(text)
    if custom_subtitle_filter and custom_subtitle_filter.preprocess then
        return custom_subtitle_filter.preprocess(text)
    end
    return text
end

local function apply_custom_trim(text)
    if custom_subtitle_filter and custom_subtitle_filter.trim then
        return custom_subtitle_filter.trim(text)
    end
    return h.trim(text)
end

------------------------------------------------------------
--- Public

--- Create an independent subtitle observer. Options: mp and subprocess (custom autocopy commands).
local function make_subtitles_observer(components)
    components = components or {}
    local mp_api = components.mp or mp
    local subprocess = components.subprocess or h.subprocess
    local public = {}
    local private = {}

    -- User selection (advanced menu)
    private.dialogs = sub_list.new()
    private.secondary_dialogs = sub_list.new()
    -- Global dialog recorder (subtitle selection menu)
    private.all_dialogs = sub_list.new()
    private.all_secondary_dialogs = sub_list.new()
    -- Manually set timings (advanced menu)
    private.user_timings = timings.new()
    -- Options
    private.autoclip_method = new_autoclip_method_selector.new()
    private.append_dialogue = false
    private.autoclip_enabled = false

    ------------------------------------------------------------
    --- Register handlers

    private.autoclip_method.register_handler(
        "clipboard",
        function(current_subtitle_lines)
            public.copy_to_clipboard("autocopy action", current_subtitle_lines.raw.primary)
        end
    )

    private.autoclip_method.register_handler(
        "goldendict",
        function(current_subtitle_lines)
            h.subprocess_detached {
                args = { "goldendict", current_subtitle_lines.get_prepared().primary },
                completion_fn = on_external_finish,
            }
        end
    )

    private.autoclip_method.register_handler("custom_command", function(current_subtitle_lines)
        if not h.is_empty(private.config.autoclip_custom_args) then
            subprocess {
                args = external_command_args(
                    current_subtitle_lines.get_prepared(),
                    private.config.autoclip_custom_args
                ),
                completion_fn = on_external_finish,
            }
        end
    end)

    ------------------------------------------------------------
    --- Private methods

    --- Read the visible subtitle on the requested track with audio-relative timings, or return nil.
    local function read_adjusted_subtitle(track)
        return subtitle.make_current { is_secondary = track, mp_api = mp_api, delay = true }
    end

    --- Record the visible primary subtitle, redrawing only when selection recording changes it.
    local function append_primary_sub()
        local current_sub = read_adjusted_subtitle("primary")
        private.all_dialogs.insert(current_sub)
        if not private.append_dialogue then
            return
        end
        if private.dialogs.insert(current_sub) then
            private.menu:update()
        end
    end

    --- Record the visible secondary subtitle once and update an active selection when it changes.
    local function append_secondary_sub()
        local current_secondary = read_adjusted_subtitle("secondary")
        private.all_secondary_dialogs.insert(current_secondary)
        if not private.append_dialogue or not current_secondary then
            return
        end
        -- Each list replaces its own entry when the subtitle is extended.
        if private.secondary_dialogs.insert(current_secondary) then
            private.menu:update()
        end
    end

    local function start_appending()
        private.append_dialogue = true
        append_primary_sub()
        append_secondary_sub()
    end

    --- Send the current subtitle lines to the active autocopy method when autocopy is on.
    local function copy_primary_sub()
        if private.autoclip_enabled then
            private.autoclip_method.call(make_current_subtitle_lines {
                dialogs = private.dialogs,
                secondary_dialogs = private.secondary_dialogs,
                clipboard_preparer = public.clipboard_prepare,
                mp = mp_api,
            })
        end
    end

    local function handle_primary_sub()
        append_primary_sub()
        copy_primary_sub()
    end

    local function notify_autocopy()
        if private.autoclip_enabled then
            copy_primary_sub()
        end
        h.notify(string.format("Autocopy has been %s.", public.autocopy_status_str()))
    end

    --- Copy the visible text of the requested track on demand.
    local function copy_subtitle(subtitle_id)
        -- subtitle_id = "secondary-sub-text" or "sub-text"
        public.copy_to_clipboard("copy-on-demand", mp_api.get_property(subtitle_id))
    end

    ------------------------------------------------------------
    --- Public methods

    function public.copy_to_clipboard(_, text)
        if platform.healthy == false then
            h.notify(platform.clip_util .. " is not installed.", "error", 5)
        end
        if not h.is_empty(text) then
            platform.copy_to_clipboard(public.clipboard_prepare(text))
        end
    end

    function public.clipboard_prepare(text)
        text = apply_custom_subtitle_filter(text)

        if private.config.clipboard_trim_enabled then
            text = apply_custom_trim(text)
        else
            text = h.remove_newlines(text)
        end

        text = public.maybe_remove_all_spaces(text)
        return text
    end

    --- Remove spaces from CJK text only when enabled and no Latin letters are present.
    function public.maybe_remove_all_spaces(str)
        if private.config.nuke_spaces ~= true then
            return str
        end
        -- Latin word boundaries remain meaningful even in otherwise Japanese text.
        if utf8.contains_latin_letters(str) then
            return str
        end
        if utf8.contains_cjk_letters(str) then
            return h.remove_all_spaces(str)
        end
        return str
    end

    function public.copy_current_primary_to_clipboard()
        copy_subtitle("sub-text")
    end

    function public.copy_current_secondary_to_clipboard()
        copy_subtitle("secondary-sub-text")
    end

    function public.user_altered()
        --- Return true if the user manually set at least start or end.
        return private.user_timings.is_set("start") or private.user_timings.is_set("end")
    end

    --- Return a manual or recorded timing boundary, or nil when neither is available.
    function public.get_timing(position)
        h.assert_in(position, { "start", "end" })
        if private.user_timings.is_set(position) then
            -- If a timing is set, it is guaranteed to be non-nil.
            return private.user_timings.get(position)
        elseif not private.dialogs.is_empty() then
            return private.dialogs.get_time(position)
        end
        return nil
    end

    --- Collect up to n_lines primary subtitles with overlapping secondary text and adjusted timings.
    --- If no primary subtitle is visible, return an empty Subtitle even when history contains earlier lines.
    function public.collect_from_all_dialogues(n_lines)
        h.assert_type(n_lines, "number")
        local current_sub = read_adjusted_subtitle("primary")
        local current_secondary_sub = read_adjusted_subtitle("secondary")
        local _, inserted_idx = private.all_dialogs.insert(current_sub)
        private.all_secondary_dialogs.insert(current_secondary_sub)
        if current_sub == nil or inserted_idx == nil then
            return subtitle.Subtitle:new() -- return a default empty new Subtitle to let consumer handle
        end
        local combined = private.all_dialogs.collect_n_subs(inserted_idx, n_lines)
        local secondary_text = private.all_secondary_dialogs.get_overlapping_text(combined)
        return subtitle.Subtitle:new {
            ["text"] = combined["text"],
            ["secondary"] = secondary_text,
            ["start"] = combined["start"],
            ["end"] = combined["end"],
        }
    end

    --- Return all recorded subtitle lines as one subtitle object.
    --- The caller has to call subs_observer.clear() afterward.
    function public.collect_from_current()
        if private.dialogs.is_empty() then
            private.dialogs.insert(read_adjusted_subtitle("primary"))
        end
        if private.secondary_dialogs.is_empty() then
            private.secondary_dialogs.insert(read_adjusted_subtitle("secondary"))
        end
        local combined =
            subtitle.make_subtitle(private.dialogs.get_text(), public.get_timing("start"), public.get_timing("end"))
        return subtitle.Subtitle:new {
            ["text"] = combined["text"],
            ["secondary"] = private.secondary_dialogs.get_overlapping_text(combined),
            ["start"] = combined["start"],
            ["end"] = combined["end"],
        }
    end

    --- Set a supported timing boundary from the current audio-relative playback position.
    function public.set_manual_timing(position)
        h.assert_in(position, { "start", "end" })
        private.user_timings.set(position, mp_api.get_property_number("time-pos") - mp_api.get_property("audio-delay"))
        h.notify(h.capitalize_first_letter(position) .. " time has been set.")
        start_appending()
    end

    --- Set a manual timing boundary from the currently visible primary subtitle.
    function public.set_manual_timing_to_sub(position)
        h.assert_in(position, { "start", "end" })
        local sub = read_adjusted_subtitle("primary")
        if sub then
            -- make_current already accounts for audio delay. Subtracting it again can move a valid start below zero.
            private.user_timings.set(position, sub[position])
            h.notify(h.capitalize_first_letter(position) .. " time has been set.")
            start_appending()
        else
            h.notify("There's no visible subtitle.", "info", 2)
        end
    end

    --- Replace the selection with the current subtitle and begin recording subsequent events.
    function public.set_to_current_sub()
        public.clear()
        if read_adjusted_subtitle("primary") then
            start_appending()
            h.notify("Timings have been set to the current sub.", "info", 2)
        else
            h.notify("There's no visible subtitle.", "info", 2)
        end
    end

    function public.clear()
        private.append_dialogue = false
        private.dialogs = sub_list.new()
        private.secondary_dialogs = sub_list.new()
        private.user_timings = timings.new()
    end

    function public.clear_all_dialogs()
        private.all_dialogs = sub_list.new()
        private.all_secondary_dialogs = sub_list.new()
    end

    function public.clear_and_notify()
        --- Clear then notify the user.
        --- Called by the OSD menu when the user presses a button to drop recorded subtitles.
        public.clear()
        h.notify("Timings have been reset.", "info", 2)
    end

    function public.is_appending()
        return private.append_dialogue
    end

    --- Include visible subtitles and return detached primary and secondary history lists.
    function public.all_subs_until_now()
        private.all_dialogs.insert(read_adjusted_subtitle("primary"))
        private.all_secondary_dialogs.insert(read_adjusted_subtitle("secondary"))
        return private.all_dialogs.get_subs_list(), private.all_secondary_dialogs.get_subs_list()
    end

    function public.recorded_subs()
        return private.dialogs.get_subs_list()
    end

    function public.get_selected_primary_text()
        return h.collapse_whitespace(private.dialogs.get_text())
    end

    function public.recorded_secondary_subs()
        return private.secondary_dialogs.get_subs_list()
    end

    --- Refresh the observer's menu after asynchronous state changes.
    function public.refresh_menu()
        return private.menu:update()
    end

    function public.autocopy_is_enabled_str()
        return private.autoclip_enabled and "enabled" or "disabled"
    end

    function public.autocopy_current_method_str()
        return public.autocopy_current_method():gsub("_", " ")
    end

    function public.autocopy_status_str()
        return string.format("%s (%s)", public.autocopy_is_enabled_str(), public.autocopy_current_method_str())
    end

    function public.autocopy_current_method()
        return private.autoclip_method.get()
    end

    function public.toggle_autocopy()
        private.autoclip_enabled = not private.autoclip_enabled
        notify_autocopy()
    end

    function public.next_autoclip_method()
        private.autoclip_method.bump()
        notify_autocopy()
    end

    function public.import_subs(subs_list)
        public.clear()
        if not h.is_empty(subs_list) then
            for _, sub in ipairs(subs_list) do
                if sub.is_secondary then
                    private.secondary_dialogs.insert(sub)
                else
                    private.dialogs.insert(sub)
                end
            end
        end
    end

    function public.has_recorded_dialogs()
        return not private.dialogs.is_empty()
    end

    --- Set up autocopy from the active config and watch both subtitle tracks for changes.
    function public.init(menu, cfg_mgr)
        cfg_mgr.fail_if_not_ready()
        private.menu = menu
        private.config = cfg_mgr.config()

        if custom_subtitle_filter and custom_subtitle_filter.init then
            custom_subtitle_filter.init({
                get_mode = function()
                    return private.config.custom_subtitle_filter_mode
                end,
            })
        end

        -- The autoclip state is copied as a local value
        -- to prevent it from being reset when the user reloads the config file.
        private.autoclip_enabled = private.config.autoclip
        private.autoclip_method.set(private.config.autoclip_method)

        mp_api.observe_property("sub-text", "string", handle_primary_sub)
        -- Extend the recorded window without copying the same primary text again.
        mp_api.observe_property("sub-end", "number", append_primary_sub)
        mp_api.observe_property("secondary-sub-text", "string", append_secondary_sub)
        -- A translation can stay on screen longer without its text changing.
        mp_api.observe_property("secondary-sub-end", "number", append_secondary_sub)
    end

    return public
end

return {
    new = make_subtitles_observer,
}
