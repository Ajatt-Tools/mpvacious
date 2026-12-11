--[[
Copyright: Ajatt-Tools and contributors; https://github.com/Ajatt-Tools
License: GNU GPL, version 3 or later; http://www.gnu.org/licenses/gpl.html

Profile switcher
]]

local h = require("helpers")

local function make_profile_switcher(opts)
    local self = {
        cfg_mgr = opts.cfg_mgr,
        ankiconnect = opts.ankiconnect,
    }
    local public = {}

    return public
end

return {
    new = make_profile_switcher,
}
