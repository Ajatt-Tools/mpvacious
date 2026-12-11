--[[
Copyright: Ajatt-Tools and contributors; https://github.com/Ajatt-Tools
License: GNU GPL, version 3 or later; http://www.gnu.org/licenses/gpl.html

Profile switcher
]]

local h = require("helpers")
local mp = require("mp")

--- Check the objects and methods used for switching before accepting any commands.
local function validate_dependencies(cfg_mgr, ankiconnect, mp_api)
    h.assert_type(cfg_mgr, "table")
    h.assert_type(cfg_mgr.is_init_done, "function")
    h.assert_type(cfg_mgr.profiles, "function")
    h.assert_type(cfg_mgr.query, "function")
    h.assert_type(cfg_mgr.next_profile, "function")
    h.assert_type(cfg_mgr.set_profile_name, "function")
    h.assert_type(ankiconnect, "table")
    h.assert_type(ankiconnect.create_deck, "function")
    h.assert_type(mp_api, "table")
    h.assert_type(mp_api.register_script_message, "function")
end

--- Create profile commands for the configured Anki client and mpv instance.
local function make_profile_switcher(opts)
    h.assert_type(opts, "table")
    local mp_api = opts.mp or mp
    validate_dependencies(opts.cfg_mgr, opts.ankiconnect, mp_api)
    local self = {
        cfg_mgr = opts.cfg_mgr,
        ankiconnect = opts.ankiconnect,
    }
    local public = {}

    ------------------------------------------------------------
    --- Private

    --- Warn and return false when a direct call arrives before configuration is loaded.
    local function can_switch_profile()
        if not self.cfg_mgr.is_init_done() then
            h.notify("Config is not ready yet.", "warn")
            return false
        end
        return true
    end

    --- Use the newly loaded deck settings before announcing the active profile.
    local function finish_profile_switch(active_name)
        public.ensure_deck()
        h.notify("Loaded profile " .. active_name)
    end

    ------------------------------------------------------------
    --- Public

    --- Create the active deck when enabled in the loaded profile.
    function public.ensure_deck()
        if self.cfg_mgr.query("create_deck") == true then
            self.ankiconnect.create_deck(self.cfg_mgr.query("deck_name"))
        end
    end

    --- Cycle to the next configured profile when configuration is ready.
    function public.load_next_profile()
        if can_switch_profile() then
            self.cfg_mgr.next_profile()
            finish_profile_switch(self.cfg_mgr.profiles().active)
        end
    end

    --- Return the newly loaded profile name, or nil if no switch took place.
    function public.set_profile(name)
        h.assert_type(name, "string")
        if not can_switch_profile() then
            return
        end
        local previous_name = self.cfg_mgr.profiles().active
        local active_name, err = self.cfg_mgr.set_profile_name(name)
        if err then
            h.notify(err, "warn", 1)
            return
        end
        -- Only a valid request for the already active profile is silent.
        if active_name == previous_name then
            return
        end
        finish_profile_switch(active_name)
        return active_name
    end

    --- Register the external command after startup and refresh the menu when its displayed deck changes.
    --- https://mpv.io/manual/stable/#lua-scripting
    function public.register_set_profile_event(menu)
        h.assert_type(menu, "table")
        h.assert_type(menu.update, "function")
        mp_api.register_script_message("subs2srs-set-profile", function(name)
            -- A script can omit the name or pass an empty argument.
            if h.is_empty(name) then
                h.notify("Profile name required: subs2srs-set-profile <name>", "warn")
                return
            end
            if public.set_profile(name) then
                menu:update()
            end
        end)
    end

    return public
end

return {
    new = make_profile_switcher,
}
