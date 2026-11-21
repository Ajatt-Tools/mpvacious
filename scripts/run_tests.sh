#!/usr/bin/env bash
# Copyright: Ajatt-Tools and contributors; https://github.com/Ajatt-Tools
# License: GNU GPL, version 3 or later; http://www.gnu.org/licenses/gpl.html

set -euo pipefail

check_test_symlink() {
    local installed=$1 checkout=$2
    if [[ ! -L "$installed" ]]; then
        printf 'Expected a development symlink at %s.\n' "$installed" >&2
        return 1
    fi
    if [[ ! "$installed" -ef "$checkout" ]]; then
        printf 'Expected %s to point to %s.\n' "$installed" "$checkout" >&2
        return 1
    fi
    if [[ ! -f "$installed/main.lua" ]]; then
        printf 'Missing script entry point: %s/main.lua\n' "$installed" >&2
        return 1
    fi
}

run_mpv_tests() {
    local script_path=$1
    MPVACIOUS_TEST=TRUE mpv \
        --no-config --load-scripts=no --no-msg-color --msg-level=statusline=no \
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
    MPV_CONFIG_DIR=${MPV_CONFIG_DIR:-"$HOME/.config/mpv"}
    # Keep standalone and mpv paths identical even when PREFIX ends in a slash.
    export MPV_CONFIG_DIR="${MPV_CONFIG_DIR%/}"
    local script_path="$MPV_CONFIG_DIR/scripts/mpvacious"
    check_test_symlink "$script_path" "$PWD/mpvacious"

    # Exercise literal percent signs in tag substitutions in every test runtime.
    export SUBS2SRS_TAGS='literal%1%%100%'
    lua tests/run.lua
    luajit tests/run.lua
    # Keep the development symlink path so config-directory inference retains the installed layout.
    run_mpv_tests "$script_path" 2>&1 | check_mpv_test_output
}

main "$@"
