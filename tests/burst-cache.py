"""Check 1581 physical and logical jobs on the read-bench.sh fixtures."""
from pathlib import Path
import subprocess
import sys

work = Path(sys.argv[1])
image = bytearray((work / "test.d81").read_bytes())
# Distinguish every page, including adjacent halves of a physical sector.
image[:20480] = bytes((i ^ (i >> 8)) & 255 for i in range(20480))
disk = work / "burst.d81"


# Physical track, cylinder-relative page. Start on each side on a miss.
requests = [(0, 18), (0, 20), (0, 0), (1, 38), (1, 19), (1, 20), (1, 21), (1, 0)]
monitor = [f'load "{work}/bench.prg" 0', "break c003", "g c000", "delete",
           "break 8:c3a0", "trace exec 8:c900", "trace exec 8:cf47", "trace exec 8:cf15"]
for i, (track, page) in enumerate(requests):
    # Odd page uses a logical READ. Otherwise issue the job from $BB2F.
    if page % 2:
        monitor += [f"> 8:000b {track+1:02x} {page:02x}", "> 8:0002 80"]
    else:
        monitor += [f"> 8:000b {track:02x} {page%20//2+1:02x}",
                    f"> 8:01ce {page//20*16:02x}", "> 8:0002 b2"]
    monitor += ["g c025" if not i else "g", f'bsave "{work}/job{i}" 0 8:0000 8:33ff']
# Prepare physical write on head 1, sector 1. Job $D0 runs JSR $BC99,
# LDA #$A5, STA ($7E),Y, JMP $C38B in buffer 0. Flush with TRKWRT_DV.
monitor += ["> 8:000b 01 01", "> 8:01ce 10", "> 8:0002 b4", "g",
            "delete", "break 8:cdd1", "> 8:0204 01",
            "> 8:0300 20 99 bc a9 a5 91 7e 4c 8b c3", "> 8:0002 d0", "g",
            "> 8:0002 a2", "g"]
expected = image.copy()
expected[10240 + 5120] = 0xa5
script = work / "burst.monitor"
# Force a mismatched track ID after the second head has read its header.
error = ["delete", "break 8:c903", "> 8:000b 03 01", "> 8:0002 80", "g", "g",
         "> 8:001f ff", "delete", "break 8:cddd", "g", f'bsave "{work}/error" 0 8:0000 8:009f']
for mode in ["stock", "directory", "cylinder", "combined"]:
    disk.write_bytes(image)
    cylinder = mode in ("cylinder", "combined")
    script.write_text("\n".join(monitor + (error if cylinder else []) + ["quit", ""]))
    rom = "rom/1581-rom.318045-02.bin" if mode == "stock" else work / mode / "1581-318045-02-patched.bin"
    with (work / f"{mode}-burst.log").open("w") as log:
        subprocess.run(["vice/vice/src/x64sc", "-default", "-pal", "-warp", "+sound",
                        "-directory", "vice/vice/data", "-drive8type", "1581", "-drive8truedrive",
                        "-drive8ram2000", *sys.argv[2:], "-dos1581", rom, "-8", disk, "-initbreak", "0xe5cd",
                        "-moncommands", script, "-monlog", "-monlogname", work / f"{mode}-burst.mon",
                        "-limitcycles", "20000000"], check=True, timeout=30, stdout=log, stderr=log)
    for i, (track, page) in enumerate(requests):
        dump = work / f"job{i}"
        ram = dump.read_bytes()
        dump.unlink()
        assert ram[2] == 0 and ram[0x8c] == 12, (mode, i)
        # $BB46-$BB50 selects the physical burst source. DOS copies to job buffer 0.
        start = 0x300 if page % 2 else (ram[0x8c] + (ram[0x9f] & 127)) * 256
        count = 256 if page % 2 else 512
        offset = (track * 40 + page) * 256
        assert ram[start:start+count] == image[offset:offset+count], (mode, i, hex(start))
        if cylinder:
            assert ram[0xc00:0x3400] == image[track*10240:(track+1)*10240], (mode, i)
    if cylinder:
        ram = (work / "error").read_bytes()
        (work / "error").unlink()
        assert (ram[2], ram[0x8c], ram[0x95]) == (2, 12, 128), mode
    assert disk.read_bytes() == expected, mode
    print(mode, "burst cache OK")
