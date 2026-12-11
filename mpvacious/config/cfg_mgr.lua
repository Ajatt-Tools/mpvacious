--[[
Copyright: Ajatt-Tools and contributors; https://github.com/Ajatt-Tools
License: GNU GPL, version 3 or later; http://www.gnu.org/licenses/gpl.html

Config management, validation, loading.
]]

local mpopt = require("mp.options")
local msg = require("mp.msg")
local h = require("helpers")
local defaults = require("config.defaults")
local cfg_utils = require("config.utils")

local default_profile_filename = "subs2srs"
local profiles_filename = "subs2srs_profiles"

--- Return the configured profile names in the order used by the menu.
local function parse_profile_names(names)
    local profile_names = {}
    for name in string.gmatch(names, "[^,]+") do
        table.insert(profile_names, name)
    end
    return profile_names
end

--- Create a profile manager with optional configuration I/O objects.
local function make_config_mgr(components)
    components = components or {}
    h.assert_type(components, "table")
    local options = components.options or mpopt
    local config_files = components.config_files or cfg_utils
    h.assert_type(options, "table")
    h.assert_type(options.read_options, "function")
    h.assert_type(config_files, "table")
    h.assert_type(config_files.create_config_file, "function")
    local self = {
        config = nil,
        encoder = nil,
        profiles = nil,
        initial_config = {},
        init_done = false,
        -- read subs2srs_profiles.conf, and keep profile names in a private ordered array
        profile_names = {},
    }
    local public = {}

    ------------------------------------------------------------
    --- Private

    local function remember_initial_config()
        if h.is_empty(self.initial_config) then
            self.initial_config = h.shallow_copy(self.config, self.initial_config)
        else
            msg.fatal("Ignoring. Initial config has been read already.")
        end
    end

    local function restore_initial_config()
        self.config = h.shallow_copy(self.initial_config, self.config)
    end

    --- Load the active name and remember the configured order for menu cycling.
    local function read_profile_list()
        options.read_options(self.profiles, profiles_filename)
        self.profile_names = parse_profile_names(self.profiles.profiles)
        msg.info("Read profile list. Defined profiles: " .. self.profiles.profiles)
    end

    --- Return the configured profile names in their listed order.
    local function get_profile_names()
        return self.profile_names
    end

    --- Apply the named profile's settings over the current configuration.
    local function read_profile(profile_name)
        options.read_options(self.config, profile_name)
        msg.info("Read config file: " .. profile_name)
    end

    local function read_default_config()
        read_profile(default_profile_filename)
    end

    --- Reload the base settings and the selected profile's overrides.
    local function set_profile_name(profile_name)
        self.profiles.active = profile_name
        public.reload_from_disk()
    end

    ------------------------------------------------------------
    --- Public

    function public.reload_from_disk()
        --- Loads default config file (subs2srs.conf), then overwrites it with current profile.
        if not h.is_empty(self.config) and not h.is_empty(self.profiles) then
            restore_initial_config()
            read_default_config()
            if self.profiles.active ~= default_profile_filename then
                read_profile(self.profiles.active)
            end
            cfg_utils.validate_config(self.config)
            if h.is_empty(self.encoder.encoder()) then
                error("encoder is not initialized.")
            end
            self.encoder.encoder().init()
        else
            msg.fatal("Attempt to load config when init hasn't been done.")
        end
    end

    --- Return the active name on success, or nil and a warning for an unknown name.
    --- Calling this before initialization raises an error.
    function public.set_profile_name(profile_name)
        h.assert_type(profile_name, "string")
        public.fail_if_not_ready()
        -- The base profile is always loaded, even when it is omitted from the menu cycle.
        if profile_name ~= default_profile_filename and not h.contains(get_profile_names(), profile_name) then
            return nil, "Unknown profile: " .. tostring(profile_name)
        end
        if profile_name ~= self.profiles.active then
            set_profile_name(profile_name)
        end
        return self.profiles.active, nil
    end

    --- Cycle through configured profiles in order, wrapping to the first name.
    function public.next_profile()
        public.fail_if_not_ready()
        local first, next, new
        for _, profile in ipairs(get_profile_names()) do
            if not first then
                first = profile
            end
            if profile == self.profiles.active then
                next = true
            elseif next then
                next = false
                new = profile
            end
        end
        if next == true or not new then
            new = first
        end
        set_profile_name(new)
    end

    --- Load the base settings and active profile, and retain the encoder for subsequent reloads.
    function public.init(encoder)
        h.assert_type(encoder, "table")
        h.assert_type(encoder.encoder, "function")
        self.encoder = encoder
        config_files.create_config_file(default_profile_filename)
        self.config = h.shallow_copy(defaults.get_default())
        self.profiles = h.shallow_copy(defaults.profiles)

        -- 'subs2srs' is the main profile, it is always loaded. 'active profile' overrides it afterward.
        -- initial state is saved to another table to maintain consistency when cycling through incomplete profiles.
        read_profile_list()
        read_default_config()
        remember_initial_config()
        if self.profiles.active ~= default_profile_filename then
            read_profile(self.profiles.active)
        end
        cfg_utils.validate_config(self.config)
        self.init_done = true
    end

    function public.is_init_done()
        return self.init_done
    end

    function public.fail_if_not_ready()
        if not self.init_done then
            error("config not loaded")
        end
    end

    function public.profiles()
        public.fail_if_not_ready()
        return self.profiles
    end

    function public.config()
        public.fail_if_not_ready()
        return self.config
    end

    function public.query(name)
        public.fail_if_not_ready()
        if self.config[name] == nil then
            error("config value is nil:" .. name)
        end
        return self.config[name]
    end

    return public
end

return {
    new = make_config_mgr,
}
