#!/usr/bin/env bash
# Exercise the 318045-02 dispatch change with a private JiffyDOS 1581 ROM.
set -eu
cd "$(dirname "$0")/.."
d=$(mktemp -d)
echo "VICE traces and local build: $d"
make jiffy OUT="$d"

# Stop at RESET_DV dispatch (X = 2). Clear I in the observed $B4 status
# and check the flags at the first job instruction, before it executes.
cat > "$d/monitor" <<'MON'
delete 1
break 8:c160 if 8:X == 02
reset 8
g
r
r fl=b0
r
break 8:c2e7
g
r
quit
MON
for variant in original patched; do
    rom=rom/JiffyDOS_1581.bin
    expected=10110000
    if [ "$variant" = patched ]; then
        rom="$d/JiffyDOS_1581-patched.bin"
        expected=10110100
    fi
    timeout 15 vice/vice/src/x64sc -default -pal -warp +sound -directory "$PWD/vice/vice/data" \
        -drive8type 1581 -drive8truedrive -drive8ram2000 -dos1581 "$(realpath "$rom")" \
        -initbreak 0xe5cd -moncommands "$d/monitor" -monlog -monlogname "$d/$variant.mon" \
        -limitcycles 9000000 > "$d/$variant.log" 2>&1
    flags=$(awk '/^\.;c160 |^\.;c2e7 / {print $8}' "$d/$variant.mon" | paste -sd ' ')
    echo "$variant (dispatch, forced, job entry): $flags"
    test "$flags" = "10110100 10110000 $expected"
done
