#!/usr/bin/env bash

if [ "${1:-}" != "--sync" ]; then
    skwd-wall-v2
    sleep 1
fi

extract_skwd_wall() {
    local pid arg skip_next first
    for pid in $(pgrep -x skwd-wall-still 2>/dev/null); do
        skip_next=0
        first=1
        while IFS= read -r -d '' arg; do
            if [ "$first" -eq 1 ]; then
                first=0
                continue
            fi
            if [ "$skip_next" -eq 1 ]; then
                skip_next=0
                continue
            fi
            case "$arg" in
                --*=*)
                    continue
                    ;;
                --fill-mode|--namespace|--layer|--blur|--dim|--frame-stream|--frame-fd|--stream-output|--stream-logical)
                    skip_next=1
                    continue
                    ;;
                -*)
                    continue
                    ;;
            esac
            if [ -f "$arg" ]; then
                printf '%s\n' "$arg"
            fi
        done < "/proc/$pid/cmdline" 2>/dev/null
    done | tail -n 1
}

wall=$(extract_skwd_wall)
if [ -z "$wall" ] || [ ! -f "$wall" ]; then
    wall=$(awww query 2>/dev/null | sed -n 's/.*image: //p' | head -n 1)
fi

echo "WALL=$wall" > /tmp/skwd-matugen.log
if [ -n "$wall" ] && [ -f "$wall" ]; then
    mkdir -p "${XDG_CACHE_HOME:-$HOME/.cache}/arfshell"
    matugen image "$wall" --source-color-index 0 >> /tmp/skwd-matugen.log 2>&1
    hyprctl reload >> /tmp/skwd-matugen.log 2>&1
    pkill -USR1 kitty 2>/dev/null || true
fi
