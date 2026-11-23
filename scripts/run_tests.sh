#!/usr/bin/env bash
# Copyright: Ajatt-Tools and contributors; https://github.com/Ajatt-Tools
# License: GNU GPL, version 3 or later; http://www.gnu.org/licenses/gpl.html

set -euo pipefail

run_mpv_tests() {
    local script_path=$1
    MPVACIOUS_TEST=TRUE mpv \
        --no-config --config-dir="$MPV_CONFIG_DIR" --load-scripts=no --no-msg-color --msg-level=statusline=no \
        --script="$script_path" --vo=null --ao=null --frames=1 \
        'av://lavfi:testsrc=duration=2:size=320x240:rate=1'
}

check_mpv_test_output() {
    # A Lua startup error can leave mpv playing until EOF with exit status 0.
    awk '
        { print }
        $0 == "[mpvacious] TESTS PASSED" { passed = 1 }
        END {
            if (!passed) {
                print "mpv exited without reporting suite success." > "/dev/stderr"
                exit 1
            }
        }
    '
}

main() {
    # mpvacious finds custom filters and writes missing settings beside its installed script.
    MPV_CONFIG_DIR=$(mktemp -d "${TMPDIR:-/tmp}/mpvacious-tests.XXXXXXXX")
    export MPV_CONFIG_DIR
    trap 'rm -rf -- "$MPV_CONFIG_DIR"' EXIT
    mkdir -p "$MPV_CONFIG_DIR/scripts" "$MPV_CONFIG_DIR/script-opts"
    local script_path="$MPV_CONFIG_DIR/scripts/mpvacious"
    ln -s "$PWD/mpvacious" "$script_path"
    # Exercise literal percent signs in tag substitutions in every test runtime.
    export SUBS2SRS_TAGS='literal%1%%100%'
    lua tests/run.lua
    luajit tests/run.lua
    # Pass the temporary symlink so mpvacious finds settings inside the test directory.
    run_mpv_tests "$script_path" 2>&1 | check_mpv_test_output
}

main "$@"
