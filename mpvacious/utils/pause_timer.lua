--[[
Copyright: Ajatt-Tools and contributors; https://github.com/Ajatt-Tools
License: GNU GPL, version 3 or later; http://www.gnu.org/licenses/gpl.html

Pause timer stops playback when reaching a set timing.
]]

local mp = require("mp")
local h = require("helpers")

--- Create an independent playback stop timer with an optional isolated mpv API.
local function make_pause_timer(components)
    components = components or {}
    local mp_api = components.mp or mp
    local pub = {}
    local stop_time

    --- Observe playback time until it passes the supplied stop boundary.
    function pub.set_stop_time(time)
        h.assert_type(time, "number")
        -- Replaying again before the pause only moves the boundary the current observer watches.
        local was_active = stop_time ~= nil
        stop_time = time
        if not was_active then
            mp_api.observe_property("time-pos", "number", pub.check_stop)
        end
    end

    --- Cancel this timer's playback observer and discard its stop boundary.
    function pub.stop()
        if stop_time == nil then
            return
        end
        mp_api.unobserve_property(pub.check_stop)
        stop_time = nil
    end

    --- Pause playback after crossing the stop boundary and unregister this timer.
    function pub.check_stop(_, time)
        -- mpv can report an unavailable playback property during loading or teardown.
        if stop_time == nil or type(time) ~= "number" then
            return
        end
        if time > stop_time then
            pub.stop()
            mp_api.set_property("pause", "yes")
        end
    end

    return pub
end

return {
    new = make_pause_timer,
}
