#!/usr/bin/env bash
# Measure a physical seek from the directory (cylinder 39) to cylinder 10.
set -eu
cd "$(dirname "$0")/.."
d=$(mktemp -d)
echo "VICE images and traces: $d"
make CACHE=directory WD1772_FAST=1 OUT="$d" all >/dev/null
java -jar tools/KickAss.jar tests/read-bench.asm -odir "$d" -o "$d/bench.prg" >/dev/null
vice/vice/src/c1541 -format seek,81 d81 "$d/test.d81" >"$d/format.log" 2>&1

# Load the directory before queuing SEEK_DV in job slot 0. Park the C64
# in the benchmark's idle loop while the drive executes the command.
cat > "$d/monitor" <<MON
load "$d/bench.prg" 0
break c003
g c000
delete
m 8:01da 8:01de
m 8:0027 8:0027
> 8:01bc 0a
> 8:0002 8c
break 8:ce89
break 8:ce8f
g c025
r
m 0088 0088
g
r
quit
MON
for wd in 1770 1772; do
    for j1 in -1 0 1; do
        for variant in stock patch; do
            rom=rom/1581-rom.318045-02.bin
            if [ "$variant" = patch ]; then rom="$d/1581-318045-02-patched.bin"; fi
            log="$d/$wd-$j1-$variant"
            timeout 20 vice/vice/src/x64sc -default -pal -warp +sound -directory "$PWD/vice/vice/data" \
                -drive8type 1581 -drive8truedrive -drive8ram2000 -drive8wd177x "$wd" -drive8j1 "$j1" \
                -dos1581 "$(realpath "$rom")" -8 "$d/test.d81" -initbreak 0xe5cd \
                -moncommands "$d/monitor" -monlog -monlogname "$log.mon" -limitcycles 16000000 > "$log.log" 2>&1
            if [ "$j1" = 1 ] || { [ "$j1" = -1 ] && [ "$wd" = 1770 ]; }; then
                ms=6
                commands="08 18 28 48  68"
            elif [ "$variant" = stock ]; then
                ms=12
                commands="09 19 29 49  69"
            else
                ms=3
                if [ "$wd" = 1770 ]; then ms=30; fi
                commands="0b 1b 2b 4b  6b"
            fi
            grep -aq "^>8:01da  $commands" "$log.mon"
            grep -aq '^>8:0027  27' "$log.mon"
            grep -aq '^>8:0088  0a' "$log.mon"
            cycles=$(awk '/^\.;ce89 / {start=$NF} /^\.;ce8f / && start {print $NF-start}' "$log.mon")
            echo "WD$wd J1=$j1 $variant: $cycles drive cycles ($ms ms/step)"
            # 29 steps at 2 MHz, plus the ROM command and polling overhead.
            test "$cycles" -ge "$((29 * 2000 * ms))"
            test "$cycles" -lt "$((29 * 2000 * ms + 200))"
        done
    done
done
