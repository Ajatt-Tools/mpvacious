-- Copyright: Ajatt-Tools and contributors; https://github.com/Ajatt-Tools
-- License: GNU GPL, version 3 or later; http://www.gnu.org/licenses/gpl.html

local h = require("helpers")
local cfg_mgr = require("config.cfg_mgr")
local profile_switcher = require("config.profile_switcher")
local fixtures = require("tests.fixtures")
local ankiconnect = require("anki.ankiconnect")
local note_exporter = require("anki.note_exporter")
local subtitle = require("subtitles.subtitle")

local PROFILE_TEST_SETTINGS = {
    subs2srs = { deck_name = "subs2srs", create_deck = false },
    french = { deck_name = "french", model_name = "French sentences" },
    english = { deck_name = "english", create_deck = true },
}

--- Load three test profiles without reading configuration files or starting an encoder.
local function make_profile_test_manager(names, active)
    local reads = {}
    local options = {}
    --- Record which files would be read and supply distinct decks for each profile.
    function options.read_options(config, name)
        table.insert(reads, name)
        if name == "subs2srs_profiles" then
            config.profiles = names or "subs2srs,french,english"
            config.active = active or config.active
        else
            h.shallow_copy(PROFILE_TEST_SETTINGS[name], config)
        end
    end
    local manager = cfg_mgr.new { options = options, config_files = { create_config_file = h.noop } }
    local encoder = { refresh_count = 0 }
    --- Count backend refreshes without running codec detection.
    function encoder.init()
        encoder.refresh_count = encoder.refresh_count + 1
    end
    manager.init { encoder = function() return encoder end }
    return manager, reads, encoder
end

--- A named switch returns the active name and reloads only when the profile changes.
local function test_named_profile_selection()
    local manager, reads, encoder = make_profile_test_manager()
    local name, err = manager.set_profile_name("english")
    h.assert_equals(name, "english")
    h.assert_equals(err, nil)
    h.assert_equals(manager.query("deck_name"), "english")
    h.assert_equals(encoder.refresh_count, 1)
    name, err = manager.set_profile_name("english")
    h.assert_equals(name, "english")
    h.assert_equals(err, nil)
    name, err = manager.set_profile_name("missing")
    h.assert_equals(name, nil)
    h.assert_equals(err, "Unknown profile: missing")
    h.assert_equals(manager.profiles().active, "english")
    h.assert_equals(reads, { "subs2srs_profiles", "subs2srs", "subs2srs", "english" })
    h.assert_equals(encoder.refresh_count, 1)
end

--- A partial profile inherits the base deck-creation setting rather than the previous profile's override.
local function test_partial_profile_overrides()
    local manager = make_profile_test_manager()
    manager.set_profile_name("english")
    h.assert_equals(manager.query("create_deck"), true)
    manager.set_profile_name("french")
    h.assert_equals(manager.query("deck_name"), "french")
    h.assert_equals(manager.query("create_deck"), false)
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

--- Return successive commands and their cumulative deck requests.
local function make_profile_switch_test_cases()
    return {
        { name = "english", decks = { "english" }, log = { "info", "Loaded profile english" } },
        { name = "english", decks = { "english" } },
        { name = "missing", decks = { "english" }, log = { "warn", "Unknown profile: missing" } },
        { cycle = true, decks = { "english" }, log = { "info", "Loaded profile subs2srs" } },
        { cycle = true, decks = { "english" }, log = { "info", "Loaded profile french" } },
        { cycle = true, decks = { "english", "english" }, log = { "info", "Loaded profile english" } },
    }
end

--- Exercise deck creation and notifications through the switcher's two command entry points.
local function test_profile_switch_commands()
    local manager = make_profile_test_manager()
    local decks = {}
    local anki = { create_deck = function(name) table.insert(decks, name) end }
    local switcher = profile_switcher.new { cfg_mgr = manager, ankiconnect = anki }
    local setup = package.loaded["tests.setup"]
    local logs = setup and setup.notification_calls.logs
    for _, case in ipairs(make_profile_switch_test_cases()) do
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
    local setup = package.loaded["tests.setup"]
    local logs = setup and setup.notification_calls.logs
    local count = logs and #logs
    local warning = { "warn", "Config is not ready yet." }
    switcher.set_profile("english")
    assert_switch_test_notification(logs, count, warning)
    count = logs and #logs
    switcher.load_next_profile()
    assert_switch_test_notification(logs, count, warning)
end

--- Capture script-message handlers by name without registering them with mpv.
local function make_profile_message_test_recorder()
    local messages = {}
    local mp_api = { register_script_message = function(name, handler) messages[name] = handler end }
    return mp_api, messages
end

--- Only successful external switches redraw the menu, using the newly loaded profile and deck.
local function test_profile_message_refreshes_menu()
    local manager = make_profile_test_manager()
    local mp_api, messages = make_profile_message_test_recorder()
    local headers = {}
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

--- An active non-base name omitted from the list still gets the unknown-profile warning.
local function test_profile_message_rejects_unlisted_active_name()
    local manager, reads = make_profile_test_manager("french", "english")
    local mp_api, messages = make_profile_message_test_recorder()
    local switcher = profile_switcher.new { cfg_mgr = manager, ankiconnect = {}, mp = mp_api }
    switcher.register_set_profile_event({})
    local setup = package.loaded["tests.setup"]
    local logs = setup and setup.notification_calls.logs
    local count = logs and #logs
    messages["subs2srs-set-profile"]("english")
    assert_switch_test_notification(logs, count, { "warn", "Unknown profile: english" })
    h.assert_equals(manager.profiles().active, "english")
    h.assert_equals(reads, { "subs2srs_profiles", "subs2srs", "english" })
end

--- Create a real exporter with recorded Anki requests and no media or clipboard I/O.
local function make_profile_test_exporter(manager, client, state)
    return note_exporter.new().init {
        cfg_mgr = manager,
        ankiconnect = client,
        quick_creation_opts = fixtures.make_quick_creation_options(state),
        subs_observer = fixtures.make_subtitle_observer(state, subtitle.make_subtitle("Bonjour", 0, 1)),
        encoder = fixtures.make_update_encoder({}, { skip_audio = true, skip_snapshot = true }),
        forvo = fixtures.make_forvo(state),
        mp = fixtures.make_mp_property_reader { filename = "episode.mkv", ["time-pos"] = 1, duration = 10 },
        notify = fixtures.make_notifier(state),
    }
end

--- Check the model lookup and the note that reaches the transport, independent of JSON key order.
local function assert_french_profile_test_export(state)
    local lookup = state.anki_requests[1].request
    h.assert_equals(lookup.action, "findModelsByName")
    h.assert_equals(lookup.params.modelNames, { "French sentences" })

    local request = state.anki_requests[#state.anki_requests].request
    h.assert_equals(request.action, "addNote")
    h.assert_equals(request.params.note.deckName, "french")
    h.assert_equals(request.params.note.modelName, "French sentences")
    h.assert_equals(request.params.note.fields.SentKanji, "Bonjour")

    local json = state.anki_transport[#state.anki_transport].request_json
    h.assert_equals(json:match('"action"%s*:%s*"([^"]*)"'), "addNote")
    h.assert_equals(json:match('"deckName"%s*:%s*"([^"]*)"'), "french")
    h.assert_equals(json:match('"modelName"%s*:%s*"([^"]*)"'), "French sentences")
    h.assert_equals(json:match('"SentKanji"%s*:%s*"([^"]*)"'), "Bonjour")
end

--- Send the requested profile messages and check the destination of the immediately following export.
local function assert_export_after_profile_messages(names)
    local manager = make_profile_test_manager()
    local state = { media_dirs = { [manager.query("ankiconnect_url")] = "/test-media" } }
    local client = fixtures.make_update_transport_test_client(state, ankiconnect.new, manager)
    local exporter = make_profile_test_exporter(manager, client, state)
    local mp_api, messages = make_profile_message_test_recorder()
    local switcher = profile_switcher.new { cfg_mgr = manager, ankiconnect = client, mp = mp_api }
    switcher.register_set_profile_event { update = h.noop }
    for _, name in ipairs(names) do
        messages["subs2srs-set-profile"](name)
    end
    exporter.export_to_anki(false)
    assert_french_profile_test_export(state)
end

--- An unknown profile request leaves the previous selection in effect for the next export.
local function test_export_after_profile_message()
    for _, names in ipairs { { "french" }, { "french", "missing" } } do
        assert_export_after_profile_messages(names)
    end
end

--- Exercise named selection and cycling through the configuration manager.
local function run_tests()
    test_named_profile_selection()
    test_partial_profile_overrides()
    test_select_unlisted_base_profile()
    test_cycle_configured_profiles()
    test_profile_switch_commands()
    test_profile_switch_before_init()
    test_profile_message_refreshes_menu()
    test_profile_message_rejects_unlisted_active_name()
    test_export_after_profile_message()
end

return { run_tests = run_tests }
