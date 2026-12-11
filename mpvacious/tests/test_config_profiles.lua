-- Copyright: Ajatt-Tools and contributors; https://github.com/Ajatt-Tools
-- License: GNU GPL, version 3 or later; http://www.gnu.org/licenses/gpl.html

local h = require("helpers")
local cfg_mgr = require("config.cfg_mgr")
local profile_switcher = require("config.profile_switcher")

--- Load three test profiles without reading configuration files or starting an encoder.
local function make_profile_test_manager(names)
    local reads = {}
    local options = {}
    --- Record which files would be read and supply distinct decks for each profile.
    function options.read_options(config, name)
        table.insert(reads, name)
        if name == "subs2srs_profiles" then
            config.profiles = names or "subs2srs,french,english"
        else
            config.deck_name = name
            config.create_deck = name == "english"
        end
    end
    local manager = cfg_mgr.new { options = options, config_files = { create_config_file = h.noop } }
    manager.init { encoder = function() return { init = h.noop } end }
    return manager, reads
end

--- A named switch returns the active name and reloads only when the profile changes.
local function test_named_profile_selection()
    local manager, reads = make_profile_test_manager()
    local name, err = manager.set_profile_name("english")
    h.assert_equals(name, "english")
    h.assert_equals(err, nil)
    h.assert_equals(manager.query("deck_name"), "english")
    name, err = manager.set_profile_name("english")
    h.assert_equals(name, "english")
    h.assert_equals(err, nil)
    name, err = manager.set_profile_name("missing")
    h.assert_equals(name, nil)
    h.assert_equals(err, "Unknown profile: missing")
    h.assert_equals(manager.profiles().active, "english")
    h.assert_equals(reads, { "subs2srs_profiles", "subs2srs", "subs2srs", "english" })
end

--- The base profile is always selectable, but only listed names participate in cycling.
local function test_select_unlisted_base_profile()
    local manager, reads = make_profile_test_manager("english,french")
    local base = "subs2srs"
    local name, err = manager.set_profile_name(base)
    h.assert_equals({ name, err }, { base })
    h.assert_equals(reads, { "subs2srs_profiles", base })
    manager.next_profile()
    h.assert_equals(manager.profiles().active, "english")
    h.assert_equals(manager.query("create_deck"), true)
    name, err = manager.set_profile_name(base)
    h.assert_equals({ name, err }, { base })
    h.assert_equals(manager.query("deck_name"), base)
    h.assert_equals(manager.query("create_deck"), false)
    h.assert_equals(reads, { "subs2srs_profiles", base, base, "english", base })
    for _, expected in ipairs { "english", "french", "english" } do
        manager.next_profile()
        h.assert_equals(manager.profiles().active, expected)
    end
end

--- Cycling follows the configured order and wraps to the base profile.
local function test_cycle_configured_profiles()
    local manager = make_profile_test_manager()
    h.assert_equals(manager.get_profile_names(), { "subs2srs", "french", "english" })
    for _, expected in ipairs { "french", "english", "subs2srs" } do
        manager.next_profile()
        h.assert_equals(manager.profiles().active, expected)
        h.assert_equals(manager.query("deck_name"), expected)
    end
end

--- Check the emitted log entry, or silence, when the standalone mpv recorder is available.
local function assert_switch_test_notification(logs, previous_count, expected)
    if logs then
        if expected then
            h.assert_equals(#logs, previous_count + 1)
            h.assert_equals(logs[#logs], expected)
        else
            h.assert_equals(#logs, previous_count)
        end
    end
end

--- Exercise deck creation and notifications through the switcher's two command entry points.
local function test_profile_switch_commands()
    local manager = make_profile_test_manager()
    local decks = {}
    local anki = { create_deck = function(name) table.insert(decks, name) end }
    local switcher = profile_switcher.new { cfg_mgr = manager, ankiconnect = anki }
    local setup = package.loaded["tests.setup"]
    local logs = setup and setup.notification_calls.logs
    for _, case in ipairs {
        { name = "english", decks = { "english" }, log = { "info", "Loaded profile english" } },
        { name = "english", decks = { "english" } },
        { name = "missing", decks = { "english" }, log = { "warn", "Unknown profile: missing" } },
        { cycle = true, decks = { "english" }, log = { "info", "Loaded profile subs2srs" } },
    } do
        local count = logs and #logs
        if case.cycle then
            switcher.load_next_profile()
        else
            switcher.set_profile(case.name)
        end
        h.assert_equals(decks, case.decks)
        assert_switch_test_notification(logs, count, case.log)
    end
end

--- Both direct commands leave an uninitialized manager and Anki untouched.
local function test_profile_switch_before_init()
    local switcher = profile_switcher.new { cfg_mgr = cfg_mgr.new(), ankiconnect = {} }
    switcher.set_profile("english")
    switcher.load_next_profile()
end

--- Only successful external switches redraw the menu, using the newly loaded profile and deck.
local function test_profile_message_refreshes_menu()
    local manager = make_profile_test_manager()
    local messages, headers = {}, {}
    local mp_api = { register_script_message = function(name, handler) messages[name] = handler end }
    local menu = {
        update = function() table.insert(headers, { manager.profiles().active, manager.query("deck_name") }) end,
    }
    local switcher = profile_switcher.new { cfg_mgr = manager, ankiconnect = { create_deck = h.noop }, mp = mp_api }
    h.assert_equals(messages, {})
    switcher.register_set_profile_event(menu)
    local select_profile = messages["subs2srs-set-profile"]
    select_profile("english")
    select_profile("english")
    select_profile("missing")
    select_profile("french")
    h.assert_equals(headers, { { "english", "english" }, { "french", "french" } })
end

--- Exercise named selection and cycling through the configuration manager.
local function run_tests()
    test_named_profile_selection()
    test_select_unlisted_base_profile()
    test_cycle_configured_profiles()
    test_profile_switch_commands()
    test_profile_switch_before_init()
    test_profile_message_refreshes_menu()
end

return { run_tests = run_tests }
