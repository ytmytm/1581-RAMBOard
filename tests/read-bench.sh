#!/usr/bin/env bash
# Run from any directory. Requires the local patched VICE build and KickAss.
set -eu
cd "$(dirname "$0")/.."
d=$(mktemp -d)
echo "VICE logs and disk image: $d"
make 1581-318045-02-patched.bin
java -jar tools/KickAss.jar tests/read-bench.asm -odir "$d" -o "$d/bench.prg" >/dev/null
python3 -c 'import sys;open(sys.argv[1],"wb").write(bytes([0,64])+bytes(range(256))*64)' "$d/payload"
vice/vice/src/c1541 -format bench,81 d81 "$d/test.d81" -write "$d/payload" payload
tail -c +3 "$d/payload" > "$d/expected"
for variant in stock patch; do
    rom=rom/1581-rom.318045-02.bin
    if [ "$variant" = patch ]; then rom=1581-318045-02-patched.bin; fi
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
quit
MON
    timeout 60 vice/vice/src/x64sc -default -pal -warp +sound -directory "$PWD/vice/vice/data" \
        -drive8type 1581 -drive8truedrive -drive8ram2000 -dos1581 "$PWD/$rom" -8 "$d/test.d81" \
        -initbreak 0xe5cd -moncommands "$d/monitor" -monlog -monlogname "$d/$variant.mon" \
        -limitcycles 80000000 > "$d/$variant.log" 2>&1
    cmp "$d/expected" "$d/$variant.data"
    cmp "$d/$variant.dir" "$d/$variant.dir2"
    grep -aq PAYLOAD "$d/$variant.dir"
    echo "$variant cycles (directory, 16 KiB file, directory after file)"
    grep -a '^Stopwatch:' "$d/$variant.mon"
done
cmp "$d/stock.dir" "$d/patch.dir"
