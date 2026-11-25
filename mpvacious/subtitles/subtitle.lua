--[[
Copyright: Ajatt-Tools and contributors; https://github.com/Ajatt-Tools
License: GNU GPL, version 3 or later; http://www.gnu.org/licenses/gpl.html

Subtitle class provides methods for storing and comparing subtitle lines.
]]

local mp = require("mp")
local h = require("helpers")

-- An ASS subtitle that changes position can repeat the same text in consecutive events.
-- One frame at 24 or 23.976 fps is about 42 ms. Allow 45 ms to cover that gap with a little margin.
local SAME_EVENT_TIME_TOLERANCE_SECONDS = 0.045

local SUBTITLE_FIELD_TYPES = {
    text = "string",
    secondary = "string",
    start = "number",
    ["end"] = "number",
    is_secondary = "boolean",
    applied_delay = "number",
}

--- Check the caller's own fields before replacing the metatable. False and zero still count as supplied.
local function assert_subtitle_fields(o)
    for field, expected_type in pairs(SUBTITLE_FIELD_TYPES) do
        local value = rawget(o, field)
        if value ~= nil then
            h.assert_type(value, expected_type)
        end
    end
end

local Subtitle = {
    ["text"] = "",
    ["secondary"] = "",
    ["start"] = -1,
    ["end"] = -1,
    ["is_secondary"] = false,
    -- Effective subtitle-minus-audio offset already applied to the timestamps.
    -- Nil means no offset is recorded on this object. Collected timings may already be adjusted.
    -- Zero means an adjustment was applied with no shift.
    ["applied_delay"] = nil,
}

--- Use the supplied table as a subtitle instance, defaulting nil or false to an empty table.
function Subtitle:new(o)
    o = o or {}
    h.assert_type(o, "table")
    assert_subtitle_fields(o)
    setmetatable(o, self)
    self.__index = self
    return o
end

--- Return a shallow copy preserving subtitle fields and class methods.
function Subtitle:clone()
    return Subtitle:new(h.shallow_copy(self))
end

--- Resolve a named track or legacy Boolean selector to its mpv property prefix.
local function make_prefix(is_secondary)
    if is_secondary and is_secondary ~= "primary" then
        return "secondary-"
    else
        return ""
    end
end

--- Return subtitle delay minus audio delay.
--- Options: is_secondary (track selector), mp_api (default: mp).
local function get_effective_delay(kwargs)
    local mp_api = kwargs.mp_api or mp
    local delay_property = make_prefix(kwargs.is_secondary) .. "sub-delay"
    return mp_api.get_property_native(delay_property) - mp_api.get_property_native("audio-delay")
end

--- Create a subtitle with the supplied text and timing boundaries.
function Subtitle:from_text(text, start_time, end_time)
    return self:new { ["text"] = text, ["start"] = start_time, ["end"] = end_time }
end

--- Create a subtitle from its text and start/end timestamps.
local function make_subtitle(text, start_time, end_time)
    return Subtitle:from_text(text, start_time, end_time)
end

--- Read the visible subtitle, optionally adjusting its raw timestamps relative to audio.
--- Return nil when no valid subtitle is visible on the selected track.
--- Options: is_secondary (track selector), mp_api (default: mp), delay (default: false).
local function make_current(kwargs)
    return Subtitle:now(kwargs)
end

--- Read the visible primary subtitle with raw timestamps by default.
--- Set delay = true to request audio-relative timestamps.
--- Return nil when the selected track has no valid subtitle timings.
--- Options: is_secondary (track selector), mp_api (default: mp), delay (default: false).
function Subtitle:now(kwargs)
    kwargs = kwargs or {}
    local mp_api = kwargs.mp_api or mp
    local prefix = make_prefix(kwargs.is_secondary)
    local this = self:new {
        ["text"] = mp_api.get_property(prefix .. "sub-text"),
        ["start"] = mp_api.get_property_number(prefix .. "sub-start"),
        ["end"] = mp_api.get_property_number(prefix .. "sub-end"),
        ["is_secondary"] = prefix == "secondary-",
    }
    if not this:is_valid() then
        return nil
    end
    if kwargs.delay then
        return this:delay(nil, mp_api)
    end
    return this
end

--- Apply and record one effective timing offset, rejecting a second application even after zero delay.
--- Raw subtitles have no applied_delay value. Clones retain an already applied numeric offset.
--- Omitted or nonnumeric offsets use the selected track's effective delay. mp_api defaults to mpv.
function Subtitle:delay(delay, mp_api)
    if self.applied_delay ~= nil then
        error("subtitle delay has already been applied", 2)
    end
    if delay == nil or type(delay) ~= "number" then
        delay = get_effective_delay { is_secondary = self.is_secondary, mp_api = mp_api or mp }
    end
    self["start"] = self["start"] + delay
    self["end"] = self["end"] + delay
    self.applied_delay = delay
    return self
end

function Subtitle:is_valid()
    return self["start"] and self["end"] and self["start"] >= 0 and self["end"] > self["start"]
end

local function is_near(first, second)
    return math.abs(first - second) <= SAME_EVENT_TIME_TOLERANCE_SECONDS
end

function Subtitle:is_same_event(other)
    return self["text"] == other["text"]
        and is_near(self["start"], other["start"])
        and is_near(self["end"], other["end"])
end

--- Return this subtitle's duration in seconds.
function Subtitle:duration()
    return self["end"] - self["start"]
end

--- Return the non-negative overlap duration with another subtitle, in seconds.
function Subtitle:overlap_duration(other)
    return math.max(0, math.min(self["end"], other["end"]) - math.max(self["start"], other["start"]))
end

--- Return true if this sub and other intersect in time. Touching boundaries do not count.
function Subtitle:overlaps_in_time(other)
    return self:overlap_duration(other) > 0
end

--- Return whether this entire timing span fits inside the other's, including equal boundaries.
function Subtitle:is_contained_within(other)
    return other.start <= self.start and self["end"] <= other["end"]
end

--- Return true for overlapping or touching spans. A tolerance also allows gaps up to that many seconds.
function Subtitle:overlaps_or_touches_in_time(other, tolerance_seconds)
    tolerance_seconds = tolerance_seconds or 0
    return self.start <= other["end"] + tolerance_seconds and other.start <= self["end"] + tolerance_seconds
end

--- Merge matching text across overlaps and short gaps in either arrival order.
function Subtitle:can_merge_with(other)
    return self.text == other.text and self:overlaps_or_touches_in_time(other, SAME_EVENT_TIME_TOLERANCE_SECONDS)
end

--- Return a clone covering both timing windows without changing either input.
function Subtitle:merge_with(other)
    local merged = self:clone()
    merged["end"] = math.max(self["end"], other["end"])
    merged["start"] = math.min(self["start"], other["start"])
    return merged
end

--- Replace both timing boundaries and return this subtitle for chaining.
function Subtitle:set_timings(start_time, end_time)
    h.assert_type(start_time, "number")
    h.assert_type(end_time, "number")
    self["start"] = start_time
    self["end"] = end_time
    return self
end

Subtitle.__eq = function(lhs, rhs)
    return lhs:is_same_event(rhs)
end

Subtitle.__lt = function(lhs, rhs)
    if lhs["start"] == rhs["start"] then
        return lhs["end"] < rhs["end"]
    else
        return lhs["start"] < rhs["start"]
    end
end

--- Use the same start-time ordering and end-time tie-breaker as <.
Subtitle.__le = function(lhs, rhs)
    return not (rhs < lhs)
end

return {
    Subtitle = Subtitle,
    get_effective_delay = get_effective_delay,
    make_subtitle = make_subtitle,
    make_current = make_current,
}
