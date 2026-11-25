--[[
Copyright: Ajatt-Tools and contributors; https://github.com/Ajatt-Tools
License: GNU GPL, version 3 or later; http://www.gnu.org/licenses/gpl.html

Subtitle construction, comparison, and timing tests.
]]

local h = require("helpers")
local subtitle = require("subtitles.subtitle")

--- Preserve supplied table identity and fields while installing subtitle methods.
local function test_constructor_preserves_table()
    for _, options in ipairs {
        {},
        { secondary = "", is_secondary = false, applied_delay = 0 },
        { text = "Line", ["start"] = 0, ["end"] = 1, extra = "retained" },
    } do
        local original = h.shallow_copy(options)
        local instance = subtitle.Subtitle:new(options)
        h.assert_equals(rawequal(instance, options), true)
        h.assert_equals(rawequal(getmetatable(options), subtitle.Subtitle), true)
        h.assert_equals(instance, original)
        h.assert_equals(type(instance.clone), "function")
    end
end

--- Retain the constructor's nil and false defaults, creating fresh default instances.
local function test_constructor_defaults()
    for _, case in ipairs { {}, { value = false } } do
        local first = subtitle.Subtitle:new(case.value)
        local second = subtitle.Subtitle:new(case.value)
        h.assert_equals(rawequal(first, second), false)
        h.assert_equals({ first.text, first["start"], first["end"] }, { "", -1, -1 })
    end
end

--- Reject non-table options before changing a prototype's method lookup state.
local function test_constructor_rejects_invalid_options()
    local prototype = subtitle.Subtitle:new {}
    for _, value in ipairs { true, 0, 1, "", "subtitle", h.noop } do
        local success, message = pcall(function() prototype:new(value) end)
        h.assert_equals(success, false)
        h.assert_equals(h.is_substr(message, "Expected type table, got " .. type(value)), true)
        h.assert_equals(rawget(prototype, "__index"), nil)
    end
end

--- Bad field values must not install subtitle methods or change the caller's fields.
local function test_constructor_rejects_invalid_fields()
    local prototype = subtitle.Subtitle:new {}
    for _, case in ipairs {
        { field = "text", value = false, expected = "string" },
        { field = "secondary", value = 0, expected = "string" },
        { field = "start", value = "10", expected = "number" },
        { field = "end", value = true, expected = "number" },
        { field = "applied_delay", value = false, expected = "number" },
        { field = "is_secondary", value = "secondary", expected = "boolean" },
    } do
        local metatable = {}
        local options = setmetatable({ [case.field] = case.value }, metatable)
        local ok, message = pcall(prototype.new, prototype, options)
        h.assert_equals(ok, false)
        h.assert_equals(h.is_substr(message, "Expected type " .. case.expected .. ", got " .. type(case.value)), true)
        h.assert_equals(rawequal(getmetatable(options), metatable), true)
        h.assert_equals(options, { [case.field] = case.value })
        h.assert_equals(rawget(prototype, "__index"), nil)
    end
end

--- Compare subtitle events within the timing tolerance.
local function test_is_same_event()
    h.assert_equals(
        subtitle.make_subtitle("Same line", 0, 2):is_same_event(subtitle.make_subtitle("Same line", 0, 2)),
        true
    )
    h.assert_equals(
        subtitle.make_subtitle("Same line", 0, 2):is_same_event(subtitle.make_subtitle("Same line", 0.04, 2.04)),
        true
    )
    h.assert_equals(
        subtitle.make_subtitle("Same line", 0, 2):is_same_event(subtitle.make_subtitle("Same line", 0.06, 2)),
        false
    )
    h.assert_equals(
        subtitle.make_subtitle("Same line", 0, 2):is_same_event(subtitle.make_subtitle("Other line", 0, 2)),
        false
    )
end

--- Compare timeline positions independently of text and the tolerance used for event equality.
local function test_inclusive_timeline_order()
    local first = subtitle.make_subtitle("Line", 1, 3)
    for _, case in ipairs {
        { other = subtitle.make_subtitle("Other", 1, 3), reverse = true },
        { other = subtitle.make_subtitle("Line", 1, 3.01), reverse = false },
        { other = subtitle.make_subtitle("Other", 2, 2.5), reverse = false },
    } do
        h.assert_equals(first <= case.other, true)
        h.assert_equals(case.other <= first, case.reverse)
    end
end

--- Verify equality delegates to subtitle event comparison.
local function test_eq_uses_same_event()
    -- __eq delegates to is_same_event: same text and timing within tolerance.
    h.assert_equals(subtitle.make_subtitle("A", 0, 2) == subtitle.make_subtitle("A", 0.04, 2.04), true)
    h.assert_equals(subtitle.make_subtitle("A", 0, 2) == subtitle.make_subtitle("A", 3, 4), false)
end

--- Containment uses exact timings regardless of text, even for extensions smaller than the jitter tolerance.
local function test_is_contained_within()
    local outer = subtitle.make_subtitle("Outer", 1, 3)
    for _, case in ipairs {
        { 1, 3, true },
        { 1, 2, true },
        { 2, 3, true },
        { 1.5, 2.5, true },
        { 0.999, 3, false },
        { 1, 3.001, false },
        { 3, 4, false },
    } do
        local start_time, end_time, expected = h.unpack(case)
        h.assert_equals(subtitle.make_subtitle("Inner", start_time, end_time):is_contained_within(outer), expected)
    end
end

--- Distinguish overlapping, touching, and disjoint subtitle windows.
local function test_time_overlap()
    local cases = {
        -- {first, second, overlaps, overlaps_or_touches}
        { subtitle.make_subtitle("A", 0, 2), subtitle.make_subtitle("B", 1, 3), true, true },
        { subtitle.make_subtitle("A", 0, 1), subtitle.make_subtitle("B", 1, 2), false, true },
        { subtitle.make_subtitle("A", 0, 1), subtitle.make_subtitle("B", 1.01, 2), false, false },
        { subtitle.make_subtitle("A", 0, 5), subtitle.make_subtitle("B", 1, 2), true, true },
    }
    for _, case in ipairs(cases) do
        local first, second, overlaps, overlaps_or_touches = h.unpack(case)
        h.assert_equals(first:overlaps_in_time(second), overlaps)
        h.assert_equals(first:overlaps_or_touches_in_time(second), overlaps_or_touches)
    end
end

--- Verify duration and symmetric overlap calculations.
local function test_duration_and_overlap_duration()
    local first = subtitle.make_subtitle("A", 0, 2)
    local cases = {
        { other = subtitle.make_subtitle("B", 1, 3), expected = 1 },
        { other = subtitle.make_subtitle("B", 2, 3), expected = 0 },
        { other = subtitle.make_subtitle("B", 3, 4), expected = 0 },
        { other = subtitle.make_subtitle("B", 0.5, 1.5), expected = 1 },
    }
    h.assert_equals(first:duration(), 2)
    for _, case in ipairs(cases) do
        h.assert_equals(first:overlap_duration(case.other), case.expected)
        h.assert_equals(case.other:overlap_duration(first), case.expected)
    end
end

--- Same-text subtitle events one frame apart can merge in either order without relaxing exact overlap checks.
local function test_can_merge_with()
    local first = subtitle.make_subtitle("A", 1, 2)
    for _, case in ipairs {
        { text = "A", start = 2, expected = true },
        { text = "A", start = 2.042, expected = true },
        { text = "A", start = 2.045, expected = true },
        { text = "A", start = 2.046, expected = false },
        { text = "B", start = 1.5, expected = false },
    } do
        local second = subtitle.make_subtitle(case.text, case.start, 3)
        h.assert_equals(first:can_merge_with(second), case.expected)
        h.assert_equals(second:can_merge_with(first), case.expected)
        h.assert_equals(first:overlaps_or_touches_in_time(second), case.start <= 2)
    end
end

--- Merging returns a new span and leaves both source subtitles unchanged.
local function test_merge_with()
    local first, second = subtitle.make_subtitle("A", 1, 2), subtitle.make_subtitle("A", 2.042, 3)
    for _, merged in ipairs { first:merge_with(second), second:merge_with(first) } do
        h.assert_equals({ merged.text, merged.start, merged["end"] }, { "A", 1, 3 })
        h.assert_equals(rawequal(merged, first) or rawequal(merged, second), false)
    end
    h.assert_equals({ first.start, first["end"], second.start, second["end"] }, { 1, 2, 2.042, 3 })
end

--- Replace clone timings without changing the source and retain chainable subtitle methods.
local function test_set_timings()
    for _, case in ipairs { { start_time = 0, end_time = 0 }, { start_time = 2.5, end_time = 7.5 } } do
        local original = subtitle.make_subtitle("Line", 3, 7)
        local copy = original:clone()
        h.assert_equals(rawequal(copy:set_timings(case.start_time, case.end_time), copy), true)
        h.assert_equals(copy["start"], case.start_time)
        h.assert_equals(copy["end"], case.end_time)
        h.assert_equals(copy:duration(), case.end_time - case.start_time)
        h.assert_equals(copy.text, "Line")
        h.assert_equals(original["start"], 3)
        h.assert_equals(original["end"], 7)
    end
end

--- Record positive, negative, and zero offsets while retaining direct timestamp access and chaining.
local function test_delay_records_applied_offset()
    for _, offset in ipairs { 0, 1.5, -2 } do
        local sub = subtitle.make_subtitle("Line", 10, 12)
        h.assert_equals(sub.applied_delay, nil)
        h.assert_equals(rawequal(sub:delay(offset), sub), true)
        h.assert_equals(sub["start"], 10 + offset)
        h.assert_equals(sub["end"], 12 + offset)
        h.assert_equals(sub.applied_delay, offset)
        h.assert_equals(sub:duration(), 2)
    end
end

--- Reject another offset without modifying the already adjusted subtitle.
local function assert_repeated_delay_test_rejected(sub, offset)
    local original = h.shallow_copy(sub)
    local success, message = pcall(sub.delay, sub, offset)
    h.assert_equals(success, false)
    h.assert_equals(h.is_substr(message, "subtitle delay has already been applied"), true)
    h.assert_equals(h.shallow_copy(sub), original)
end

--- A second application is forbidden for original and cloned subtitles, including zero offsets.
local function test_delay_rejects_reapplication()
    for _, first_offset in ipairs { 0, 1.5, -2 } do
        for _, second_offset in ipairs { 0, first_offset, -first_offset } do
            local sub = subtitle.make_subtitle("Line", 10, 12):delay(first_offset)
            assert_repeated_delay_test_rejected(sub, second_offset)
            local copy = sub:clone()
            h.assert_equals(copy.applied_delay, first_offset)
            assert_repeated_delay_test_rejected(copy, second_offset)
        end
    end
end

--- Delaying a raw clone leaves its source raw and eligible for its own independent adjustment.
local function test_delay_preserves_raw_clone_source()
    for _, offset in ipairs { 0, 1.5, -2 } do
        local original = subtitle.make_subtitle("Line", 10, 12)
        local copy = original:clone():delay(offset)
        h.assert_equals(original.applied_delay, nil)
        h.assert_equals({ original["start"], original["end"] }, { 10, 12 })
        original:delay(offset + 1)
        h.assert_equals(copy.applied_delay, offset)
        h.assert_equals({ copy["start"], copy["end"] }, { 10 + offset, 12 + offset })
    end
end

--- Supply independent subtitle and audio delays for timing tests.
local function make_mp_stub_for_tests(delays)
    delays = delays or { ["sub-delay"] = 10, ["secondary-sub-delay"] = 3, ["audio-delay"] = 1 }
    --- Return the requested timing offset.
    local function get_property_native(name)
        return delays[name]
    end
    return { get_property_native = get_property_native }
end

--- An implicit offset uses the subtitle's track and the explicitly supplied API.
local function assert_default_delay_test_case(is_secondary, value)
    local mp_api = make_mp_stub_for_tests { ["sub-delay"] = -2, ["secondary-sub-delay"] = 1, ["audio-delay"] = 1 }
    local sub = subtitle.Subtitle:new { text = "Line", ["start"] = 10, ["end"] = 12, is_secondary = is_secondary }
    local expected = -3
    if is_secondary then expected = 0 end
    h.assert_equals(rawequal(sub:delay(value, mp_api), sub), true)
    h.assert_equals(sub.applied_delay, expected)
    h.assert_equals({ sub["start"], sub["end"] }, { 10 + expected, 12 + expected })
end

--- Omitted and nonnumeric offsets retain the documented fallback without numeric-string coercion.
local function test_delay_uses_injected_default_offset()
    for _, is_secondary in ipairs { false, true } do
        for _, case in ipairs { {}, { value = false }, { value = "2" }, { value = {} }, { value = h.noop } } do
            assert_default_delay_test_case(is_secondary, case.value)
        end
    end
end

--- Apply each subtitle track's delay relative to audio.
local function test_get_effective_delay()
    local mp_stub = make_mp_stub_for_tests()
    local cases = {
        { is_secondary = false, expected_start = 10, expected_end = 11 },
        { is_secondary = true, expected_start = 3, expected_end = 4 },
        { is_secondary = "primary", expected_start = 10, expected_end = 11 },
        { is_secondary = "secondary", expected_start = 3, expected_end = 4 },
        { expected_start = 10, expected_end = 11 },
    }
    for _, case in ipairs(cases) do
        local options = { is_secondary = case.is_secondary, mp_api = mp_stub }
        local original = h.shallow_copy(options)
        local shifted = subtitle.make_subtitle("Line", 1, 2):delay(subtitle.get_effective_delay(options))
        h.assert_equals(shifted["start"], case.expected_start)
        h.assert_equals(shifted["end"], case.expected_end)
        h.assert_equals(options, original)
    end
end

--- Preserve zero and negative effective offsets for independently delayed subtitle tracks.
local function test_get_effective_delay_offsets()
    for _, case in ipairs {
        { primary = -2, secondary = 1, audio = 0.5, expected_primary = -2.5, expected_secondary = 0.5 },
        { primary = 1, secondary = 1, audio = 1, expected_primary = 0, expected_secondary = 0 },
        { primary = 0, secondary = -3, audio = -1, expected_primary = 1, expected_secondary = -2 },
    } do
        local mp_api = make_mp_stub_for_tests {
            ["sub-delay"] = case.primary,
            ["secondary-sub-delay"] = case.secondary,
            ["audio-delay"] = case.audio,
        }
        h.assert_equals(subtitle.get_effective_delay { is_secondary = false, mp_api = mp_api }, case.expected_primary)
        h.assert_equals(subtitle.get_effective_delay { is_secondary = true, mp_api = mp_api }, case.expected_secondary)
    end
end

--- Supply visible primary and secondary subtitle properties without changing mp.
local function make_current_subtitle_test_api(visible)
    local properties = {
        ["sub-text"] = "Primary",
        ["secondary-sub-text"] = "Secondary",
        ["sub-start"] = 1,
        ["sub-end"] = 2,
        ["secondary-sub-start"] = 4,
        ["secondary-sub-end"] = 6,
        ["sub-delay"] = 10,
        ["secondary-sub-delay"] = 3,
        ["audio-delay"] = 1,
    }
    return {
        get_property = function(name) return properties[name] end,
        get_property_number = function(name)
            if visible then return properties[name] end
            return nil
        end,
        get_property_native = function(name) return properties[name] end,
    }
end

--- Verify one adjusted track read or the absence of subtitle timings.
local function assert_make_current_test_case(case)
    local mp_api = make_current_subtitle_test_api(case.visible)
    local current = subtitle.make_current { is_secondary = case.secondary, mp_api = mp_api, delay = true }
    if case.visible then
        h.assert_equals(current.text, case.text)
        h.assert_equals(current["start"], case.start_time)
        h.assert_equals(current["end"], case.end_time)
        h.assert_equals(current.is_secondary, case.secondary == true or case.secondary == "secondary")
        h.assert_equals(
            current.applied_delay,
            subtitle.get_effective_delay { is_secondary = case.secondary, mp_api = mp_api }
        )
    else
        h.assert_equals(current, nil)
    end
end

--- Collect visible tracks with delays applied and reject absent subtitle timings.
local function test_make_current()
    for _, case in ipairs {
        { secondary = false, visible = true, text = "Primary", start_time = 10, end_time = 11 },
        { secondary = true, visible = true, text = "Secondary", start_time = 6, end_time = 8 },
        { secondary = "primary", visible = true, text = "Primary", start_time = 10, end_time = 11 },
        { secondary = "secondary", visible = true, text = "Secondary", start_time = 6, end_time = 8 },
        { visible = true, text = "Primary", start_time = 10, end_time = 11 },
        { secondary = false, visible = false },
        { secondary = true, visible = false },
        { secondary = "primary", visible = false },
        { secondary = "secondary", visible = false },
    } do
        assert_make_current_test_case(case)
    end
end

--- Read raw subtitles without requiring delay properties or modifying the caller's options.
local function assert_raw_current_test_case(case, delay)
    local mp_api = make_current_subtitle_test_api(true)
    mp_api.get_property_native = nil
    local options = { is_secondary = case.selector, mp_api = mp_api, delay = delay }
    local original = h.shallow_copy(options)
    local current = subtitle.make_current(options)
    h.assert_equals(current.text, case.text)
    h.assert_equals({ current["start"], current["end"] }, { case.start_time, case.end_time })
    h.assert_equals(current.is_secondary, case.secondary)
    h.assert_equals(current.applied_delay, nil)
    h.assert_equals(current:duration(), case.end_time - case.start_time)
    h.assert_equals(h.shallow_copy(subtitle.Subtitle:now(options)), h.shallow_copy(current))
    h.assert_equals(options, original)
end

--- False or omitted delay preserves source timestamps for Boolean, named, and default selectors.
local function test_make_current_raw_options()
    for _, case in ipairs {
        { selector = false, secondary = false, text = "Primary", start_time = 1, end_time = 2 },
        { selector = true, secondary = true, text = "Secondary", start_time = 4, end_time = 6 },
        { selector = "primary", secondary = false, text = "Primary", start_time = 1, end_time = 2 },
        { selector = "secondary", secondary = true, text = "Secondary", start_time = 4, end_time = 6 },
        { secondary = false, text = "Primary", start_time = 1, end_time = 2 },
    } do
        assert_raw_current_test_case(case, false)
        assert_raw_current_test_case(case, nil)
    end
end

--- Both public readers accept omitted options on the default mpv API.
local function test_current_without_options()
    h.assert_equals(subtitle.Subtitle:now(), subtitle.Subtitle:now {})
    h.assert_equals(subtitle.make_current(), subtitle.make_current {})
end

--- Missing timing properties reject raw and adjusted reads before consulting delay properties.
local function test_make_current_options_without_visible_subtitle()
    for _, delay in ipairs { false, true } do
        for _, selector in ipairs { false, true, "primary", "secondary" } do
            local mp_api = make_current_subtitle_test_api(false)
            mp_api.get_property_native = nil
            local options = { is_secondary = selector, mp_api = mp_api, delay = delay }
            h.assert_equals(subtitle.make_current(options), nil)
            h.assert_equals(subtitle.Subtitle:now(options), nil)
        end
    end
end

--- Validate both numeric boundaries before changing either subtitle timestamp.
local function test_set_timings_rejects_invalid_types_atomically()
    for _, case in ipairs {
        { first = "10", last = 20 },
        { first = 10, last = "20" },
        { last = 20 },
        { first = 10 },
        { first = false, last = 20 },
        { first = 10, last = {} },
    } do
        local sub = subtitle.make_subtitle("Line", 1, 2)
        local original = h.shallow_copy(sub)
        local success, message = pcall(sub.set_timings, sub, case.first, case.last)
        h.assert_equals(success, false)
        h.assert_equals(h.is_substr(message, "Expected type number, got "), true)
        h.assert_equals(h.shallow_copy(sub), original)
    end
end

--- Verify clones preserve methods and all fields while owning their scalar values.
local function test_clone()
    for _, case in ipairs { { text = "Primary" }, { text = "" }, {} } do
        local original = subtitle.Subtitle:new {
            text = case.text,
            secondary = "Secondary",
            ["start"] = 1,
            ["end"] = 3,
            is_secondary = true,
            extra = { source = "test" },
        }
        local cloned = original:clone()
        h.assert_equals(rawequal(cloned, original), false)
        h.assert_equals(cloned, original)
        h.assert_equals(rawget(cloned, "text"), rawget(original, "text"))
        h.assert_equals(getmetatable(cloned), getmetatable(original))
        h.assert_equals(cloned:duration(), 2)
        h.assert_equals(rawequal(cloned.extra, original.extra), true)
        cloned.text, cloned.secondary, cloned["end"] = "Changed", "Changed translation", 5
        h.assert_equals(rawget(original, "text"), case.text)
        h.assert_equals(original.secondary, "Secondary")
        h.assert_equals(original:duration(), 2)
        h.assert_equals(cloned:duration(), 4)
    end
end

--- Run subtitle comparison, construction, cloning, and timing tests.
local function run_tests()
    test_constructor_preserves_table()
    test_constructor_defaults()
    test_constructor_rejects_invalid_options()
    test_constructor_rejects_invalid_fields()
    test_is_same_event()
    test_eq_uses_same_event()
    test_inclusive_timeline_order()
    test_time_overlap()
    test_is_contained_within()
    test_duration_and_overlap_duration()
    test_can_merge_with()
    test_merge_with()
    test_set_timings()
    test_set_timings_rejects_invalid_types_atomically()
    test_delay_records_applied_offset()
    test_delay_rejects_reapplication()
    test_delay_preserves_raw_clone_source()
    test_get_effective_delay()
    test_delay_uses_injected_default_offset()
    test_get_effective_delay_offsets()
    test_make_current()
    test_make_current_raw_options()
    test_current_without_options()
    test_make_current_options_without_visible_subtitle()
    test_clone()
end

return {
    run_tests = run_tests,
}
