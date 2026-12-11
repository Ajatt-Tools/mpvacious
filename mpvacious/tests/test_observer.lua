--[[
Copyright: Ajatt-Tools and contributors; https://github.com/Ajatt-Tools
License: GNU GPL, version 3 or later; http://www.gnu.org/licenses/gpl.html

Subtitle observer tests.
]]

local h = require("helpers")
local subtitle = require("subtitles.subtitle")
local subtitles_observer = require("subtitles.observer")
local Menu = require("menu.menu")
local OSD = require("menu.osd_styler")
local fixtures = require("tests.fixtures")
local defaults = require("config.defaults")

--- Construct a secondary subtitle with the real class methods and metatable.
local function make_test_secondary_sub(text, start_time, end_time)
    local sub = subtitle.Subtitle:new {
        text = text,
        ["start"] = start_time,
        ["end"] = end_time,
        is_secondary = true,
    }
    return sub
end

--- Verify recorded subtitle selections remain isolated between observer instances.
local function test_instances_keep_recorded_subs_isolated()
    local first = subtitles_observer.new()
    local second = subtitles_observer.new()
    first.import_subs { subtitle.make_subtitle("First", 0, 1) }
    second.import_subs { subtitle.make_subtitle("Second", 1, 2) }
    h.assert_equals(first.get_selected_primary_text(), "First")
    h.assert_equals(second.get_selected_primary_text(), "Second")
end

--- Verify imported tracks retain methods and clearing resets both selections.
local function test_import_subs_separates_tracks_and_clear_resets_selection()
    local observer = subtitles_observer.new()
    observer.import_subs {
        subtitle.make_subtitle("Primary", 0, 1),
        make_test_secondary_sub("Secondary", 0, 1),
    }
    h.assert_equals(observer.get_selected_primary_text(), "Primary")
    h.assert_equals(observer.recorded_secondary_subs()[1]["text"], "Secondary")
    h.assert_equals(observer.recorded_secondary_subs()[1]:duration(), 1)
    h.assert_equals(observer.collect_from_current().secondary, "Secondary")
    h.assert_equals(observer.get_timing("start"), 0)
    observer.clear()
    h.assert_equals(observer.has_recorded_dialogs(), false)
    h.assert_equals(#observer.recorded_secondary_subs(), 0)
    h.assert_equals(observer.get_timing("start"), nil)
end

--- Verify cycling one observer's autocopy method does not alter another.
local function test_autoclip_method_state_is_isolated()
    local first = subtitles_observer.new()
    local second = subtitles_observer.new()
    first.next_autoclip_method()
    h.assert_equals(first.autocopy_current_method(), "goldendict")
    h.assert_equals(second.autocopy_current_method(), "clipboard")
end

--- A menu-wrapped autocopy toggle redraws the enabled and disabled status.
local function test_autocopy_toggle_refreshes_open_menu()
    local observer = subtitles_observer.new()
    local redraws = 0
    local menu = Menu:new {
        active = true,
        overlay = {
            --- Count overlay redraws without rendering an mpv overlay.
            update = function() redraws = redraws + 1 end,
        },
    }
    --- Supply the observer's current autocopy status as menu text.
    menu.make_osd = function()
        return { get_text = observer.autocopy_is_enabled_str }
    end
    local toggle = menu:with_update { observer.toggle_autocopy }
    for _, expected in ipairs { "enabled", "disabled" } do
        toggle()
        h.assert_equals(menu.overlay.data, expected)
        h.assert_equals(observer.autocopy_is_enabled_str(), expected)
    end
    h.assert_equals(redraws, 2)
end

--- Supply visible subtitle tracks with independent delays for isolated observer tests.
local function make_observer_api_test_properties()
    return {
        ["sub-text"] = "Primary",
        ["sub-start"] = 10,
        ["sub-end"] = 12,
        ["secondary-sub-text"] = "Secondary",
        ["secondary-sub-start"] = 11,
        ["secondary-sub-end"] = 13,
        ["sub-delay"] = 2,
        ["secondary-sub-delay"] = 1,
        ["audio-delay"] = 0.5,
    }
end

local AUTOCOPY_FALLBACK_TEST_CONFIG = {
    autoclip = false,
    autoclip_method = "custom_command",
    autoclip_custom_args = "lookup %MPV_PRIMARY% %MPV_SECONDARY%",
}

--- Create a test observer that records autocopy command arguments without launching a process.
local function make_autocopy_test_observer(api, menu)
    local commands = {}
    local observer = subtitles_observer.new {
        mp = api,
        subprocess = function(request) table.insert(commands, request.args) end,
    }
    observer.init(menu, fixtures.make_config_manager(AUTOCOPY_FALLBACK_TEST_CONFIG))
    return observer, commands
end

--- Capture both subtitle arguments at the command boundary without launching a process.
local function assert_autocopy_fallback_test_case(case)
    local properties = make_observer_api_test_properties()
    if case.no_primary then
        properties["sub-text"] = nil
    end
    local api, _, reads = fixtures.make_subtitle_observer_test_api(properties)
    local observer, commands = make_autocopy_test_observer(api, {})
    observer.import_subs(case.recorded)
    observer.toggle_autocopy()
    h.assert_equals(commands, case.commands)
    h.assert_equals({ reads["sub-text"] or 0, reads["secondary-sub-text"] or 0 }, case.reads)
end

--- Autocopy prefers each track's recorded text and dispatches nothing without primary text.
local function test_autocopy_track_fallback_reads()
    local primary = subtitle.make_subtitle("Recorded", 1, 2)
    local secondary = make_test_secondary_sub("Translation", 1, 2)
    for _, case in ipairs {
        { recorded = {}, reads = { 1, 1 }, commands = { { "lookup", "Primary", "Secondary" } } },
        { recorded = { primary }, reads = { 0, 1 }, commands = { { "lookup", "Recorded", "Secondary" } } },
        { recorded = { secondary }, reads = { 1, 0 }, commands = { { "lookup", "Primary", "Translation" } } },
        { recorded = { primary, secondary }, reads = { 0, 0 }, commands = { { "lookup", "Recorded", "Translation" } } },
        { recorded = {}, no_primary = true, reads = { 1, 0 }, commands = {} },
    } do
        assert_autocopy_fallback_test_case(case)
    end
end

--- Register callbacks only on the supplied API and collect its independently delayed tracks.
local function test_injected_api_observers_and_history()
    local properties = make_observer_api_test_properties()
    local api, observers = fixtures.make_subtitle_observer_test_api(properties)
    local observer = subtitles_observer.new { mp = api }
    observer.init({}, fixtures.make_config_manager { autoclip = false, autoclip_method = "clipboard" })
    for _, name in ipairs { "sub-text", "secondary-sub-text" } do
        h.assert_equals(observers[name].format, "string")
        observers[name].callback()
    end
    properties["sub-text"], properties["secondary-sub-text"] = nil, nil
    local primary, secondary = observer.all_subs_until_now()
    h.assert_equals(#primary, 1)
    h.assert_equals(#secondary, 1)
    h.assert_equals(primary[1].text, "Primary")
    h.assert_equals({ primary[1]["start"], primary[1]["end"], primary[1].is_secondary }, { 11.5, 13.5, false })
    h.assert_equals(secondary[1].text, "Secondary")
    h.assert_equals({ secondary[1]["start"], secondary[1]["end"], secondary[1].is_secondary }, { 11.5, 13.5, true })
end

--- Read current subtitles through each observer's own API for either collection entry point.
local function test_injected_api_current_collection()
    for _, method in ipairs { "collect_from_current", "collect_from_all_dialogues" } do
        local api = fixtures.make_subtitle_observer_test_api(make_observer_api_test_properties())
        local observer = subtitles_observer.new { mp = api }
        local collected = observer[method](1)
        h.assert_equals(collected.text, "Primary")
        h.assert_equals(collected.secondary, "Secondary")
        h.assert_equals({ collected["start"], collected["end"] }, { 11.5, 13.5 })
    end
end

--- Initialize one observer with optional selection recording and observable text reads and redraws.
local function make_append_subtitle_test_context(recording)
    local properties = make_observer_api_test_properties()
    local api, observers, reads = fixtures.make_subtitle_observer_test_api(properties)
    local state = { update_count = 0 }
    local observer = subtitles_observer.new { mp = api }
    observer.init(
        fixtures.make_subtitle_observer_test_menu(state),
        fixtures.make_config_manager { autoclip = false, autoclip_method = "clipboard" }
    )
    if recording then observer.set_to_current_sub() end
    return { observer = observer, properties = properties, observers = observers, reads = reads, state = state }
end

--- Quick collection from the second subtitle event must return the merged line.
local function test_quick_collection_from_merged_subtitle()
    for _, with_next in ipairs { false, true } do
        local ctx = make_append_subtitle_test_context(false)
        ctx.properties["sub-delay"], ctx.properties["audio-delay"] = 0, 0
        ctx.properties["sub-text"], ctx.properties["sub-start"], ctx.properties["sub-end"] = "Earlier", 0, 2
        ctx.observers["sub-text"].callback()
        ctx.properties["sub-text"], ctx.properties["sub-start"], ctx.properties["sub-end"] = "Line", 0, 1
        ctx.observers["sub-text"].callback()
        if with_next then
            ctx.properties["sub-text"], ctx.properties["sub-start"], ctx.properties["sub-end"] = "Next", 3, 4
            ctx.observers["sub-text"].callback()
        end
        ctx.properties["sub-text"], ctx.properties["sub-start"], ctx.properties["sub-end"] = "Line", 1.042, 2
        -- The first collection merges the two events. The second finds the merged line already stored.
        for _ = 1, 2 do
            local collected = ctx.observer.collect_from_all_dialogues(1)
            h.assert_equals({ collected.text, collected.start, collected["end"] }, { "Line", 0, 2 })
        end
    end
end

--- Make a track unavailable without delivering another property callback.
local function hide_test_subtitle(properties, prefix)
    for _, suffix in ipairs { "text", "start", "end" } do
        properties[prefix .. suffix] = nil
    end
end

--- Reject an invalid line count before reading either track or recording visible subtitles.
local function test_quick_collection_rejects_invalid_count()
    for _, primary_visible in ipairs { true, false } do
        local properties = make_observer_api_test_properties()
        if not primary_visible then
            hide_test_subtitle(properties, "sub-")
        end
        local api, _, reads = fixtures.make_subtitle_observer_test_api(properties)
        local observer = subtitles_observer.new { mp = api }
        for _, case in ipairs { {}, { count = "1" }, { count = false } } do
            local ok, message = pcall(observer.collect_from_all_dialogues, case.count)
            h.assert_equals(ok, false)
            h.assert_equals(h.is_substr(message, "Expected type number, got " .. type(case.count)), true)
            h.assert_equals(reads, {})
        end
        hide_test_subtitle(properties, "sub-")
        hide_test_subtitle(properties, "secondary-sub-")
        h.assert_equals({ observer.all_subs_until_now() }, { {}, {} })
    end
end

--- Read a callback's subtitle once, storing it in history and only updating an active selection.
local function assert_append_subtitle_test_case(case, recording)
    local ctx = make_append_subtitle_test_context(recording)
    local before = ctx.state.update_count
    ctx.reads[case.property] = 0
    ctx.properties[case.property] = "Next subtitle"
    ctx.properties["sub-start"], ctx.properties["secondary-sub-start"] = 20, 20
    ctx.properties["sub-end"], ctx.properties["secondary-sub-end"] = 22, 22
    ctx.observers[case.property].callback()
    h.assert_equals(ctx.reads[case.property], 1)
    local selected = ctx.observer[case.selection]()
    -- The history accessor also records visible subtitles. Hide this one so only the callback can supply it.
    hide_test_subtitle(ctx.properties, case.prefix)
    local histories = { ctx.observer.all_subs_until_now() }
    local expected_history, expected_selected, expected_updates = 1, 0, before
    if recording then
        expected_history, expected_selected, expected_updates = 2, 2, before + 1
    end
    h.assert_equals(#histories[case.history], expected_history)
    h.assert_equals(#selected, expected_selected)
    h.assert_equals(ctx.state.update_count, expected_updates)
    h.assert_equals(histories[case.history][expected_history].text, "Next subtitle")
end

--- Describe the primary and secondary callback boundaries without sharing mutable scenarios.
local function make_append_callback_test_cases()
    return {
        { property = "sub-text", prefix = "sub-", selection = "recorded_subs", history = 1 },
        {
            property = "secondary-sub-text",
            prefix = "secondary-sub-",
            selection = "recorded_secondary_subs",
            history = 2,
        },
    }
end

--- Primary and secondary callbacks use the same early-return policy with or without recording.
local function test_append_subtitle_reads_once()
    for _, recording in ipairs { false, true } do
        for _, case in ipairs(make_append_callback_test_cases()) do
            assert_append_subtitle_test_case(case, recording)
        end
    end
end

--- An end-only extension redraws the recorded translation once. An exact repeat does not.
local function test_secondary_end_extension_redraw()
    local ctx = make_append_subtitle_test_context(true)
    local before = ctx.state.update_count
    local expected_end = ctx.observer.recorded_secondary_subs()[1]["end"] + 2
    ctx.properties["secondary-sub-end"] = ctx.properties["secondary-sub-end"] + 2
    ctx.reads["secondary-sub-text"] = 0
    for delivery, property in ipairs { "secondary-sub-end", "secondary-sub-text" } do
        ctx.observers[property].callback(property, ctx.properties[property])
        h.assert_equals(ctx.reads["secondary-sub-text"], delivery)
        h.assert_equals(ctx.state.update_count, before + 1)
        local selection = ctx.observer.recorded_secondary_subs()
        h.assert_equals({ #selection, selection[1]["end"] }, { 1, expected_end })
    end
    hide_test_subtitle(ctx.properties, "secondary-sub-")
    local _, history = ctx.observer.all_subs_until_now()
    h.assert_equals({ #history, history[1]["end"] }, { 1, expected_end })
end

--- Deliver a visible secondary event using the registered text or timing callback.
local function deliver_secondary_test_event(ctx, text, start_time, end_time, property)
    ctx.properties["secondary-sub-text"] = text
    ctx.properties["secondary-sub-start"] = start_time
    ctx.properties["secondary-sub-end"] = end_time
    ctx.observers[property].callback(property, ctx.properties[property])
end

--- A backward seek and end correction must leave only the revised event in both lists.
local function test_secondary_end_extension_after_seek()
    local ctx = make_append_subtitle_test_context(true)
    deliver_secondary_test_event(ctx, "Later", 20, 22, "secondary-sub-text")
    deliver_secondary_test_event(ctx, "Secondary", 11, 13, "secondary-sub-text")
    local before = ctx.state.update_count
    deliver_secondary_test_event(ctx, "Secondary", 11, 14, "secondary-sub-end")
    deliver_secondary_test_event(ctx, "Secondary", 11, 14, "secondary-sub-text")
    h.assert_equals(ctx.state.update_count, before + 1)
    hide_test_subtitle(ctx.properties, "secondary-sub-")
    local _, history = ctx.observer.all_subs_until_now()
    for _, list in ipairs { history, ctx.observer.recorded_secondary_subs() } do
        h.assert_equals(#list, 2)
        h.assert_equals({ list[1].text, list[1].start, list[1]["end"] }, { "Secondary", 11.5, 14.5 })
        h.assert_equals({ list[2].text, list[2].start, list[2]["end"] }, { "Later", 20.5, 22.5 })
    end
end

--- A history correction must not change the translation exported from an earlier menu selection.
local function test_imported_secondary_selection_keeps_original_end()
    local ctx = make_append_subtitle_test_context(false)
    deliver_secondary_test_event(ctx, "Translation", 8, 9, "secondary-sub-text")
    local primary, secondary = ctx.observer.all_subs_until_now()
    ctx.observer.import_subs { primary[1], secondary[1] }
    h.assert_equals(ctx.observer.is_appending(), false)
    h.assert_equals(ctx.observer.collect_from_current().secondary, "")
    deliver_secondary_test_event(ctx, "Translation", 8, 14, "secondary-sub-end")
    hide_test_subtitle(ctx.properties, "secondary-sub-")
    local _, history = ctx.observer.all_subs_until_now()
    h.assert_equals(#history, 1)
    h.assert_equals(history[1]["end"], 14.5)
    h.assert_equals(ctx.observer.recorded_secondary_subs()[1]["end"], 9.5)
    h.assert_equals(ctx.observer.collect_from_current().secondary, "")
    -- Selecting the corrected history entry now includes the translation in the same primary window.
    ctx.observer.import_subs { primary[1], history[1] }
    h.assert_equals(ctx.observer.collect_from_current().secondary, "Translation")
end

--- Capture detached history, selection, and redraw state before delivering an inert callback.
local function snapshot_append_subtitle_test_state(ctx)
    return h.deep_copy {
        histories = { ctx.observer.all_subs_until_now() },
        primary = ctx.observer.recorded_subs(),
        secondary = ctx.observer.recorded_secondary_subs(),
        updates = ctx.state.update_count,
    }
end

--- Duplicate events and disappearing subtitles must not change history, selection, or redraws.
local function assert_inert_append_subtitle_test_case(case, recording, disappeared)
    local ctx = make_append_subtitle_test_context(recording)
    local before = snapshot_append_subtitle_test_state(ctx)
    if disappeared then
        hide_test_subtitle(ctx.properties, case.prefix)
    end
    ctx.reads[case.property] = 0
    ctx.observers[case.property].callback()
    h.assert_equals(ctx.reads[case.property], 1)
    h.assert_equals(snapshot_append_subtitle_test_state(ctx), before)
end

--- Exercise both track callbacks with and without an active recording selection.
local function test_append_subtitle_inert_events()
    for _, recording in ipairs { false, true } do
        for _, disappeared in ipairs { false, true } do
            for _, case in ipairs(make_append_callback_test_cases()) do
                assert_inert_append_subtitle_test_case(case, recording, disappeared)
            end
        end
    end
end

--- Initialize clipboard preparation without registering observers on the shared mp API.
local function make_nuke_spaces_test_observer(enabled)
    local api = fixtures.make_subtitle_observer_test_api({})
    local observer = subtitles_observer.new { mp = api }
    observer.init(
        {},
        fixtures.make_config_manager {
            nuke_spaces = enabled,
            autoclip = false,
            autoclip_method = "clipboard",
            clipboard_trim_enabled = false,
        }
    )
    return observer
end

local NUKE_SPACES_TEST_CASES = {
    { text = "日 本", enabled = "日本" },
    { text = "日　本 語", enabled = "日　本語" }, -- Keep the U+3000 space even when removing the ASCII one.
    { text = "Latin words", enabled = "Latin words" },
    { text = "日本 語", enabled = "日本語" },
    { text = "こんにちは 世界", enabled = "こんにちは世界" },
    { text = "カタ カナ", enabled = "カタカナ" },
    { text = "ｶﾀ ｶﾅ", enabled = "ｶﾀｶﾅ" },
    { text = "한 국어", enabled = "한국어" },
    { text = "𠀀 語", enabled = "𠀀語" },
    { text = "日本\t語", enabled = "日本語" },
    { text = "日本 語 123 😊", enabled = "日本語123😊" },
    { text = "hello world", enabled = "hello world" },
    { text = "héllo héllo", enabled = "héllo héllo" },
    { text = "é é", enabled = "é é" },
    { text = "č č", enabled = "č č" },
    { text = "ắ ắ", enabled = "ắ ắ" },
    { text = "é 日本 語", enabled = "é 日本 語" },
    { text = "hello 日本 語", enabled = "hello 日本 語" },
    { text = "日本 語 é", enabled = "日本 語 é" },
    { text = "ɐ 日本 語", enabled = "ɐ 日本 語" },
    { text = "Ａ 日本 語", enabled = "Ａ 日本 語" },
    { text = "𐞀 日本 語", enabled = "𐞀 日本 語" },
    { text = "привет мир", enabled = "привет мир" },
    { text = "γειά σου", enabled = "γειά σου" },
    { text = "مرحبا بالعالم", enabled = "مرحبا بالعالم" },
    { text = "123 ! 😊", enabled = "123 ! 😊" },
    { text = "× ÷ 日本 語", enabled = "×÷日本語" },
    { text = "ꭥ 日本 語", enabled = "ꭥ日本語" }, -- U+AB65 is Greek, despite its block name.
    { text = "", enabled = "" },
}

--- Exercise the real detection and clipboard path with the heuristic enabled and disabled.
local function test_nuke_spaces_script_policy()
    for _, enabled in ipairs { true, false } do
        local observer = make_nuke_spaces_test_observer(enabled)
        for _, case in ipairs(NUKE_SPACES_TEST_CASES) do
            local expected = case.text
            if enabled then
                expected = case.enabled
            end
            h.assert_equals(observer.maybe_remove_all_spaces(case.text), expected)
            h.assert_equals(observer.clipboard_prepare(case.text), expected)
        end
    end
end

--- Manual negative timestamps override recorded timings until the selection is cleared.
local function assert_manual_timing_fallback_test_case(position, time)
    local ctx = make_append_subtitle_test_context(false)
    ctx.properties["sub-text"], ctx.properties["secondary-sub-text"] = nil, nil
    ctx.observer.import_subs { subtitle.make_subtitle("Recorded", 10, 20) }
    h.assert_equals({ ctx.observer.get_timing("start"), ctx.observer.get_timing("end") }, { 10, 20 })
    h.assert_equals(ctx.observer.user_altered(), false)
    ctx.properties["time-pos"] = time + ctx.properties["audio-delay"]
    ctx.observer.set_manual_timing(position)
    h.assert_equals(ctx.observer.get_timing(position), time)
    h.assert_equals(ctx.observer.user_altered(), true)
    local other_position, other_time = "end", 20
    if position == "end" then
        other_position, other_time = "start", 10
    end
    h.assert_equals(ctx.observer.get_timing(other_position), other_time)
    ctx.observer.clear()
    h.assert_equals(ctx.observer.get_timing("start"), nil)
    h.assert_equals(ctx.observer.get_timing("end"), nil)
    h.assert_equals(ctx.observer.collect_from_current():is_valid(), false)
    h.assert_equals(ctx.observer.user_altered(), false)
end

--- Show the difference between an unset boundary and a signed audio-relative timestamp.
local function test_menu_timing_display()
    local ctx = make_append_subtitle_test_context(false)
    h.assert_equals(OSD:new():timing(ctx.observer.get_timing("start")):get_text(), "empty")
    for _, case in ipairs {
        { time = -0.25, expected = "-00m00s250ms" },
        { time = -1, expected = "-00m01s000ms" },
        { time = 0, expected = "00m00s000ms" },
        { time = 1.5, expected = "00m01s500ms" },
    } do
        ctx.properties["time-pos"] = case.time + ctx.properties["audio-delay"]
        ctx.observer.set_manual_timing("start")
        h.assert_equals(OSD:new():timing(ctx.observer.get_timing("start")):get_text(), case.expected)
    end
end

--- Retain recorded fallback for unset boundaries while honoring negative and zero manual values.
local function test_manual_timing_fallback()
    for _, position in ipairs { "start", "end" } do
        for _, time in ipairs { -2.5, -1, 0, 3 } do
            assert_manual_timing_fallback_test_case(position, time)
        end
    end
end

--- A longer primary line updates the recorded end without sending its text to the clipboard command twice.
local function test_primary_end_change_does_not_repeat_autocopy()
    local properties = make_observer_api_test_properties()
    local api, observers = fixtures.make_subtitle_observer_test_api(properties)
    local observer, commands =
        make_autocopy_test_observer(api, fixtures.make_subtitle_observer_test_menu { update_count = 0 })
    observer.set_to_current_sub()
    observer.toggle_autocopy()
    h.assert_equals(#commands, 1)
    properties["sub-end"] = 14
    h.assert_equals(observers["sub-end"].format, "number")
    observers["sub-end"].callback()
    h.assert_equals(observer.collect_from_current()["end"], 15.5)
    h.assert_equals(#commands, 1)
end

--- Extend the recorded event so its end can be distinguished from a manually fixed end.
local function assert_extended_subtitle_test_window(ctx, position, expected)
    ctx.properties["sub-end"] = ctx.properties["sub-end"] + 2
    ctx.observers["sub-end"].callback()
    local extended_end = expected[2] + 2
    h.assert_equals(ctx.observer.recorded_subs()[1]["end"], extended_end)
    local collected = ctx.observer.collect_from_current()
    if position == "end" then
        h.assert_equals(collected["end"], expected[2])
    else
        h.assert_equals(collected["end"], extended_end)
    end
    h.assert_equals(collected["start"], expected[1])
end

--- Selecting either visible boundary must preserve the adjusted subtitle window used for export.
local function test_manual_timing_to_visible_subtitle()
    for _, case in ipairs {
        { sub_delay = 0, audio_delay = 1, expected = { 0.5, 2 } },
        { sub_delay = 2, audio_delay = 0.5, expected = { 3, 4.5 } },
    } do
        for _, position in ipairs { "start", "end" } do
            local ctx = make_append_subtitle_test_context(false)
            ctx.properties["sub-start"], ctx.properties["sub-end"] = 1.5, 3
            ctx.properties["sub-delay"], ctx.properties["audio-delay"] = case.sub_delay, case.audio_delay
            ctx.observer.set_manual_timing_to_sub(position)
            local collected = ctx.observer.collect_from_current()
            h.assert_equals(ctx.observer.user_altered(), true)
            h.assert_equals({ collected["start"], collected["end"] }, case.expected)
            h.assert_equals(collected:is_valid(), true)
            assert_extended_subtitle_test_window(ctx, position, case.expected)
        end
    end
end

--- An omitted setting removes spaces in the reported Japanese sentence, while false opts out.
local function test_default_nuke_spaces_policy()
    local text = "確定申告 どうしよう…。 いや もちろん申告する。 納税もするけど"
    local compacted = "確定申告どうしよう…。いやもちろん申告する。納税もするけど"
    for _, case in ipairs {
        { expected = compacted },
        { enabled = false, expected = text },
        { enabled = true, expected = compacted },
    } do
        local config = defaults.get_default()
        if case.enabled ~= nil then
            config.nuke_spaces = case.enabled
        end
        local api = fixtures.make_subtitle_observer_test_api({})
        local observer = subtitles_observer.new { mp = api }
        observer.init({}, fixtures.make_config_manager(config))
        h.assert_equals(observer.clipboard_prepare(text), case.expected)
    end
end

--- Run observer instance, selection, API-injection, clipboard, and menu-refresh regressions.
local function run_tests()
    test_instances_keep_recorded_subs_isolated()
    test_import_subs_separates_tracks_and_clear_resets_selection()
    test_autoclip_method_state_is_isolated()
    test_autocopy_toggle_refreshes_open_menu()
    test_injected_api_observers_and_history()
    test_autocopy_track_fallback_reads()
    test_injected_api_current_collection()
    test_quick_collection_rejects_invalid_count()
    test_quick_collection_from_merged_subtitle()
    test_append_subtitle_reads_once()
    test_secondary_end_extension_redraw()
    test_secondary_end_extension_after_seek()
    test_imported_secondary_selection_keeps_original_end()
    test_append_subtitle_inert_events()
    test_nuke_spaces_script_policy()
    test_manual_timing_fallback()
    test_menu_timing_display()
    test_manual_timing_to_visible_subtitle()
    test_primary_end_change_does_not_repeat_autocopy()
    test_default_nuke_spaces_policy()
end

return {
    run_tests = run_tests,
}
