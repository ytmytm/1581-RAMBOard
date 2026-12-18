#!/usr/bin/env bash
# Run from any directory. Requires the local patched VICE build and KickAss.
set -eu
cd "$(dirname "$0")/.."
target=all
original=rom/1581-rom.318045-02.bin
patched=1581-318045-02-patched.bin
if [ "${1:-}" = jiffy ]; then
    target=jiffy
    original=rom/JiffyDOS_1581.bin
    patched=JiffyDOS_1581-patched.bin
fi
echo "Testing $original and its cache variants"
d=$(mktemp -d)
echo "VICE logs and disk image: $d"
controller=(-drive8wd177x "${WD177X:-1770}" -drive8j1 "${J1:--1}")
for mode in directory cylinder combined; do
    make CACHE="$mode" OUT="$d/$mode" "$target" >/dev/null
done
java -jar tools/KickAss.jar tests/read-bench.asm -odir "$d" -o "$d/bench.prg" >/dev/null
python3 -c 'import sys;open(sys.argv[1],"wb").write(bytes([0,64])+bytes(range(256))*64)' "$d/payload"
vice/vice/src/c1541 -format bench,81 d81 "$d/test.d81" -write "$d/payload" payload
vice/vice/src/c1541 -format other,81 d81 "$d/other.d81" -write "$d/payload" alternate
tail -c +3 "$d/payload" > "$d/expected"
# Force name lookup past both the 11-slot boundary and the head switch.
printf '\000\100\252' > "$d/tiny"
printf '\000\100\125' > "$d/last"
files=()
for i in $(seq 0 158); do files+=(-write "$d/tiny" "f$i"); done
vice/vice/src/c1541 -format many,81 d81 "$d/many.d81" "${files[@]}" -write "$d/last" f159 > "$d/fixture.log"
for variant in stock patch cylinder combined; do
    rom=$original
    if [ "$variant" = patch ]; then rom="$d/directory/$patched"; fi
    if [ "$variant" = combined ] || [ "$variant" = cylinder ]; then rom="$d/$variant/$patched"; fi
    cp "$d/many.d81" "$d/$variant-many.d81"
    cp "$d/test.d81" "$d/$variant.d81"
    cp "$d/other.d81" "$d/$variant-other.d81"
    cat > "$d/monitor" <<MON
load "$d/bench.prg" 0
break c003
stopwatch reset
g c000
stopwatch
bsave "$d/$variant.dir" 0 4000 405d
> c100 07 50 41 59 4c 4f 41 44
stopwatch reset
g c000
stopwatch
bsave "$d/$variant.data" 0 4000 7fff
> c100 01 24
stopwatch reset
g c000
stopwatch
bsave "$d/$variant.dir2" 0 4000 405d
bsave "$d/$variant.before-save" 0 4000 40ff
> c100 03 4e 45 57
g c110
> c100 01 24
g c000
bsave "$d/$variant.saved-dir" 0 4000 407f
> c100 03 4e 45 57
g c000
bsave "$d/$variant.saved-data" 0 4000 40ff
> c100 05 53 3a 4e 45 57
g c150
> c100 01 24
g c000
bsave "$d/$variant.scratched" 0 4000 405d
attach "$d/$variant-other.d81" 8
g c000
bsave "$d/$variant.swapped" 0 4000 405d
> c100 0b 2f 30 3a 50 2c 01 00 a0 00 2c 43
g c150
> c100 04 2f 30 3a 50
g c150
> c100 08 4e 3a 53 55 42 2c 38 31
g c150
> c100 01 24
g c000
bsave "$d/$variant.partition" 0 4000 403d
> c100 01 2f
g c150
> c100 01 24
g c000
bsave "$d/$variant.root" 0 4000 407d
> c100 01 49
g c150
> c100 01 24
g c000
bsave "$d/$variant.init" 0 4000 407d
> c100 07 4d 49 53 53 49 4e 47
break c025
g c000
r
reset 8
attach "$d/$variant-many.d81" 8
> c100 04 46 31 35 39
g c000
> 4000 00
stopwatch reset
g c000
stopwatch
bsave "$d/$variant.last" 0 4000 4000
> c100 03 4e 45 57
g c110
> c100 01 24
fill 4000 55ff 00
stopwatch reset
g c000
stopwatch
bsave "$d/$variant.many-saved" 0 4000 55ff
> c100 05 53 3a 4e 45 57
g c150
> c100 01 24
fill 4000 55ff 00
stopwatch reset
g c000
stopwatch
bsave "$d/$variant.many-scratched" 0 4000 55ff
detach 8
> c100 04 46 31 35 39
g c000
r
quit
MON
    timeout 60 vice/vice/src/x64sc -default -pal -warp +sound -directory "$PWD/vice/vice/data" \
        -drive8type 1581 -drive8truedrive -drive8ram2000 "${controller[@]}" -dos1581 "$(realpath "$rom")" -8 "$d/$variant.d81" \
        -initbreak 0xe5cd -moncommands "$d/monitor" -monlog -monlogname "$d/$variant.mon" \
        -limitcycles 160000000 > "$d/$variant.log" 2>&1
    cmp "$d/expected" "$d/$variant.data"
    cmp "$d/$variant.dir" "$d/$variant.dir2"
    grep -aq PAYLOAD "$d/$variant.dir"
    grep -aq NEW "$d/$variant.saved-dir"
    cmp "$d/$variant.before-save" "$d/$variant.saved-data"
    cmp "$d/$variant.dir" "$d/$variant.scratched"
    # With a 6 ms step, stock DOS can retain just the old title. Check
    # every byte against the known fixture, including the new title on all patches.
    if [ "$variant" = stock ]; then
        LC_ALL=C sed 's/"PAYLOAD"  /"ALTERNATE"/' "$d/stock.dir" > "$d/stale-title"
        LC_ALL=C sed 's/"BENCH /"OTHER /' "$d/stale-title" > "$d/expected-swap"
    fi
    if [ "$variant" = stock ] && [ "$target" = jiffy ] && cmp -s "$d/stock.dir" "$d/stock.swapped"; then
        echo "XFAIL: unpatched JiffyDOS returned the previous directory immediately after the swap"
    elif [ "$variant" = stock ] && cmp -s "$d/stale-title" "$d/stock.swapped"; then
        echo "XFAIL: stock DOS returned BENCH with ALTERNATE immediately after the swap"
    else
        cmp "$d/expected-swap" "$d/$variant.swapped"
    fi
    grep -aq SUB "$d/$variant.partition"
    grep -aq OTHER "$d/$variant.root"
    grep -aq ALTERNATE "$d/$variant.root"
    cmp "$d/$variant.root" "$d/$variant.init"
    test "$(grep -aic 'Stop on  exec c025)' "$d/$variant.mon")" -eq 2
    cmp "$d/$variant.last" <(tail -c 1 "$d/last")
    grep -aq '"NEW"' "$d/$variant.many-saved"
    if grep -aq '"NEW"' "$d/$variant.many-scratched"; then exit 1; fi
    echo "$variant cycles (directory, 16 KiB file, directory after file, repeated LOAD of file 160, large directory after SAVE and after SCRATCH)"
    grep -a '^Stopwatch:' "$d/$variant.mon"
done
for variant in patch cylinder combined; do
    for listing in dir partition root many-saved many-scratched; do
        cmp "$d/stock.$listing" "$d/$variant.$listing"
    done
done

# SP_WRITE must recompute P on each side of cylinder 43. Stop FORMAT_DV
# before it sends WRITE TRACK. Use a disposable disk after all timed tests.
if [ "${PRECOMP_FIX:-1}" = 1 ]; then
    cat > "$d/precomp.monitor" <<MON
load "$d/bench.prg" 0
break c003
g c000
delete
break 8:c736
> 8:000b 2b 01
> 8:01ce 00
> 8:01e0 aa
> 8:0002 a6
g c025
break 8:cdd1
g
> 8:000b 2a 01
> 8:0002 a6
g
g
break 8:c3e9
> 8:01e3 f8
> 8:0002 8e
g
quit
MON
    timeout 30 vice/vice/src/x64sc -default -pal -warp +sound -directory "$PWD/vice/vice/data" \
        -drive8type 1581 -drive8truedrive -drive8ram2000 "${controller[@]}" -dos1581 "$d/directory/$patched" -8 "$d/test.d81" \
        -initbreak 0xe5cd -moncommands "$d/precomp.monitor" -monlog -monlogname "$d/precomp.mon" \
        -limitcycles 20000000 > "$d/precomp.log" 2>&1
    # A at the two WRITE SECTOR calls, their job results, then WRITE TRACK.
    commands=$(sed -nE 's/^\.8:(c736|cdd1|c3e9) .* A:([0-9A-F]{2}) .*/\2/p' "$d/precomp.mon" | paste -sd ' ')
    test "$commands" = "A8 00 AA 00 FA"
fi

python3 tests/burst-cache.py "$d" "$original" "$patched" "${controller[@]}"
