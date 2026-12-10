--[[
Copyright: Ajatt-Tools and contributors; https://github.com/Ajatt-Tools
License: GNU GPL, version 3 or later; http://www.gnu.org/licenses/gpl.html

Subtitle list remembers selected subtitle lines.
]]

local h = require("helpers")
local Range = require("utils.range")
local subtitle = require("subtitles.subtitle")
local speech_collector = require("subtitles.collector")
local MAX_SUB_GAP_SECONDS = 20 -- stop joining lines separated by a longer gap
local SHORT_SUB_SECONDS = 1
local MIN_SUB_OVERLAP_RATIO = 0.5
local MIN_SHORT_SUB_OVERLAP_RATIO = 0.75

--- Collapse whitespace in collected subtitle text.
local function flatten_subtitle_text(text)
    return h.remove_leading_trailing_spaces(h.collapse_whitespace(text))
end

--- Return the minimum overlap ratio for the shorter subtitle.
local function required_overlap_ratio(shorter_duration)
    if shorter_duration < SHORT_SUB_SECONDS then
        return MIN_SHORT_SUB_OVERLAP_RATIO
    end
    return MIN_SUB_OVERLAP_RATIO
end

--- Check that two subtitle windows overlap beyond timing noise.
local function overlaps_enough(sub, window)
    local shorter_duration = math.min(sub:duration(), window:duration())
    return shorter_duration > 0
        and sub:overlap_duration(window) >= shorter_duration * required_overlap_ratio(shorter_duration)
end

--- Collect matching indices before removal so a bridging subtitle can join more than one span.
local function find_overlapping_indices(subs_list, sub)
    local indices = {}
    for index, existing in ipairs(subs_list) do
        if existing:can_merge_with(sub) then
            table.insert(indices, index)
        end
    end
    return indices
end

--- Remove from the end so earlier indices stay valid.
local function remove_entries(list, indices)
    for index = #indices, 1, -1 do
        table.remove(list, indices[index])
    end
end

--- Return the incoming subtitle if unique, or a new span covering it and all matching entries.
local function merge_overlapping(elements, sub)
    if #elements == 0 then
        return sub
    end
    local start_time, end_time = sub.start, sub["end"]
    for _, existing in ipairs(elements) do
        start_time = math.min(start_time, existing.start)
        end_time = math.max(end_time, existing["end"])
    end
    return sub:clone():set_timings(start_time, end_time)
end

--- Create an ordered collection of selected subtitles.
local function make_sub_list()
    local self = { subs_list = {}, end_time = nil }
    local public = {}

    --- Return the start or end time of the selected subtitles.
    function public.get_time(position)
        h.assert_in(position, { "start", "end" })
        h.assert_equals(public.is_empty(), false)
        if position == "start" then
            return self.subs_list[1][position]
        end
        -- return the pre-computed cached end time.
        return self.end_time
    end

    --- Return collected subtitle text with adjacent boundary lines deduplicated.
    function public.get_text()
        -- Dedup applies to every list (primary, secondary), collapsing adjacent
        -- multiline sub expansions into one continuous dialog string.
        local collector = speech_collector.new()
        for _, sub in ipairs(self.subs_list) do
            collector.append_sub(sub)
        end
        return collector.get_all_as_string()
    end

    --- Collect up to n_subs subtitles starting at the stored index and return them as one Subtitle
    --- spanning from that line's start to the latest end among the collected subtitles. Collection stops
    --- early if the next subtitle starts MAX_SUB_GAP_SECONDS or more after that end.
    --- Text is joined by the speech collector, which removes boundary line overlap
    --- between consecutive time-overlapping subtitles.
    function public.collect_n_subs(inserted_idx, n_subs)
        h.assert_equals(Range:new { from = 1, to = #self.subs_list }:contains(inserted_idx), true)
        h.assert_type(n_subs, "number")

        local collector = speech_collector.new()
        local start_time = self.subs_list[inserted_idx]["start"]
        local end_time = self.subs_list[inserted_idx]["end"]
        local collected_count = 0
        -- this subtitle should come later than the start subtitle.
        for idx = inserted_idx, #self.subs_list do
            local sub = self.subs_list[idx]
            if collected_count >= n_subs or sub["start"] - end_time >= MAX_SUB_GAP_SECONDS then
                break
            end
            collector.append_sub(sub)
            end_time = math.max(sub["end"], end_time)
            collected_count = collected_count + 1
        end
        return subtitle.make_subtitle(collector.get_all_as_string(), start_time, end_time)
    end

    --- Return the text of all subs overlapping the given time window, as one line.
    --- Used to align secondary (translation) text with the primary text's time span:
    --- primary and secondary subtitles have independent timings, so collecting secondary
    --- text by line count or by the currently visible subtitle would misalign it with the
    --- primary text. Small boundary intersections are treated as timing noise.
    --- Boundary overlap between consecutive subtitles is removed by the speech collector,
    --- and the result is flattened to a single whitespace-collapsed, trimmed line.
    --- `window` is the selected primary Subtitle. Normal subtitles must overlap at least
    --- half of the shorter subtitle. Subtitles shorter than one second must overlap by 75%.
    function public.get_overlapping_text(window)
        local collector = speech_collector.new()
        for _, sub in ipairs(self.subs_list) do
            if overlaps_enough(sub, window) then
                collector.append_sub(sub)
            end
        end
        return flatten_subtitle_text(collector.get_all_as_string())
    end

    --- Event-level guard and expansion.
    --- The same sub event is offered repeatedly (on every sub change and on every collect call).
    --- Exact duplicates (same text and timing) are skipped.
    --- A backward seek can revisit any same-text event that overlaps, touches, or falls within a short timing gap.
    --- Text-overlap cleanup for multiline expansion is intentionally delayed until get_text()/collect_n_subs(),
    --- where the selected output window is known.
    --- Insert a subtitle, skipping duplicate events and expanding adjacent ones.
    --- A new, unmerged line is stored by reference. Clone it before changing its timings elsewhere,
    --- since the list order and cached end time depend on the stored timings.
    --- Return whether the list changed and the stored index, or false and nil for an absent or empty event.
    function public.insert(sub)
        if sub == nil or h.is_empty(sub.text) then
            return false, nil
        end
        local overlap_indices = find_overlapping_indices(self.subs_list, sub)
        local overlap_elements = h.map(overlap_indices, function(idx) return self.subs_list[idx] end)
        if #overlap_elements == 1 then
            local stored = overlap_elements[1]
            -- Check for a duplicate before merging.
            -- Otherwise a small change to the merged end can look like timing jitter,
            -- and the stored subtitle ends too early.
            if sub:is_contained_within(stored) or stored:is_same_event(sub) then
                return false, overlap_indices[1]
            end
        end
        local merged_sub = merge_overlapping(overlap_elements, sub)
        remove_entries(self.subs_list, overlap_indices)
        local insertion_point = h.upper_bound(self.subs_list, merged_sub)
        table.insert(self.subs_list, insertion_point, merged_sub)

        -- cache maximum end time.
        self.end_time = math.max(self.end_time or merged_sub["end"], merged_sub["end"])
        return true, insertion_point
    end

    --- Return a detached list of shared subtitle objects. Clone a subtitle before retiming it.
    function public.get_subs_list()
        -- Return a shallow copy so callers can't mutate the internal list.
        local copy = {}
        for key, value in pairs(self.subs_list) do
            copy[key] = value
        end
        return copy
    end

    --- Report whether any subtitles have been collected.
    function public.is_empty()
        return h.is_empty(self.subs_list)
    end

    return public
end

return {
    new = make_sub_list,
    overlaps_enough = overlaps_enough,
}
