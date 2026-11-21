#!/usr/bin/env bash
# Copyright: Ajatt-Tools and contributors; https://github.com/Ajatt-Tools
# License: GNU GPL, version 3 or later; http://www.gnu.org/licenses/gpl.html

set -euo pipefail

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

run_mpv_tests "${1:?Expected the installed mpvacious script path}" 2>&1 | check_mpv_test_output
