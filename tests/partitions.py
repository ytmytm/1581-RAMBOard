"""Check native CBM partitions in VICE. Run from the repository root.
Pass --jiffy to additionally test your private JiffyDOS 1581 drive ROM.
"""
import argparse
import re
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--jiffy", action="store_true")
args = parser.parse_args()
root = Path.cwd()
work = Path(tempfile.mkdtemp(prefix="1581-partitions-"))
print(f"Images, payloads and monitor logs: {work}", flush=True)

source = (root / "tests/read-bench.asm").read_text().replace("ldy #$41", "ldy #$80")
source += """
.pc = $c180
status:
    lda #15
    ldx #8
    ldy #15
    jsr $ffba
    lda #0
    jsr $ffbd
    jsr $ffc0
    ldx #15
    jsr $ffc6
    ldy #0
readStatus:
    jsr $ffcf
    sta $c200,y
    iny
    cmp #13
    bne readStatus
    jsr $ffcc
    lda #15
    jsr $ffc3
    jmp $c003
"""
(work / "bench.asm").write_text(source)
subprocess.run(["java", "-jar", root / "tools/KickAss.jar", work / "bench.asm",
                "-o", work / "bench.prg"], check=True, stdout=subprocess.DEVNULL)
families = [("stock", root / "rom/1581-rom.318045-02.bin", [])]
if args.jiffy:
    families.append(("jiffy", root / "rom/JiffyDOS_1581.bin", ["-define", "ROM1581_JIFFYDOS"]))

for family, original, rom_flags in families:
    assert original.is_file(), original
    for mode in ["original", "directory", "combined"]:
        dest = work / f"{family}-{mode}"
        dest.mkdir()
        rom = original
        if mode != "original":
            subprocess.run(["java", "-jar", root / "tools/KickAss.jar",
                            root / "rampatch.asm", "-odir", dest, *rom_flags,
                            *(["-define", "FULL_CYLINDER"] if mode == "combined" else [])],
                           check=True, stdout=subprocess.DEVNULL)
            rom = dest / ("JiffyDOS_1581-patched.bin" if family == "jiffy"
                          else "1581-318045-02-patched.bin")
        image = dest / "disk.d81"
        subprocess.run([root / "vice/vice/src/c1541", "-format", "root,81", "d81", image],
                       check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        monitor = [f'load "{work}/bench.prg" 0', "break c003"]
        checks = []
        statuses = []

        def call(name, entry, tag, status=b"00"):
            if isinstance(name, str):
                name = name.encode()
            monitor.extend([f"> c100 {len(name):02x} {name.hex(' ')}", f"g {entry}",
                            "fill c200 c23f 00", "g c180",
                            f'bsave "{dest}/{tag}.status" 0 c200 c23f'])
            statuses.append((tag, status))

        def command(name, tag, status=b"00"):
            call(name, "c150", tag, status)

        def listing(tag, present, absent=()):
            monitor.append("fill 4000 47ff 00")
            call("$", "c000", tag)
            monitor.append(f'bsave "{dest}/{tag}.dir" 0 4000 47ff')
            checks.append(("dir", tag, present, absent))

        def save(name, value, tag):
            monitor.append(f"fill 4000 7fff {value:02x}")
            call(name, "c110", tag)

        def load(name, value, tag):
            monitor.append("fill 4000 7fff 00")
            call(name, "c000", tag)
            monitor.append(f'bsave "{dest}/{tag}.data" 0 4000 7fff')
            checks.append(("data", tag, value))

        save("SAME", 0x11, "root-save")
        # Native CBM syntax uses binary start T/S and a little-endian block count.
        command(b"/0:P,\x01\x00\xf0\x00,C", "create-p")
        command(b"/0:Q,\x08\x00\xf0\x00,C", "create-q")
        listing("root-before", ["ROOT", "SAME", "P", "Q"])
        for part, value in [("P", 0x22), ("Q", 0x33)]:
            command(f"/0:{part}", f"select-{part}")
            command(f"N:{part}VOL,81", f"format-{part}")
            save("SAME", value, f"save-{part}")
            save("OTHER", value + 1, f"other-{part}")
            load("SAME", value, f"read-{part}")
            listing(f"listing-{part}", [part + "VOL", "SAME", "OTHER"])
            load("OTHER", value + 1, f"read-other-{part}")
            command("/", f"leave-{part}")
            load("SAME", 0x11, f"root-after-{part}")
        # Alternate between independently cached directories with matching names.
        for part, value in [("P", 0x22), ("Q", 0x33), ("P", 0x22)]:
            tag = f"reenter-{len(statuses)}"
            command(f"/0:{part}", tag)
            load("SAME", value, tag + "-data")
            command("/", tag + "-root")
        command("/0:P", "scratch-select")
        command("S:OTHER", "scratch")
        listing("scratched", ["PVOL", "SAME"], ["OTHER"])
        command("I", "init")
        load("SAME", 0x11, "after-init")
        command("/", "root-final")
        listing("root-final", ["ROOT", "SAME", "P", "Q"], ["OTHER"])
        monitor.extend(["reset 8"])
        load("SAME", 0x11, "after-reset")
        command("/0:Q", "after-reset-select")
        load("SAME", 0x33, "after-reset-part")
        (dest / "monitor").write_text("\n".join(monitor + ["quit", ""]))
        with (dest / "vice.log").open("w") as log:
            subprocess.run([root / "vice/vice/src/x64sc", "-default", "-pal", "-warp",
                            "+sound", "-directory", root / "vice/vice/data", "-drive8type",
                            "1581", "-drive8truedrive", "-drive8ram2000", "-dos1581", rom,
                            "-8", image, "-initbreak", "0xe5cd", "-moncommands",
                            dest / "monitor", "-monlog", "-monlogname", dest / "trace",
                            "-limitcycles", "900000000"], check=True, timeout=240,
                           stdout=log, stderr=subprocess.STDOUT)
        for tag, expected in statuses:
            status = (dest / f"{tag}.status").read_bytes().split(b"\r")[0]
            assert status.startswith(expected + b","), (dest, tag, status)
        for kind, tag, *expected in checks:
            if kind == "data":
                assert (dest / f"{tag}.data").read_bytes() == bytes([expected[0]]) * 16384, (dest, tag)
            else:
                data = (dest / f"{tag}.dir").read_bytes()
                for name in expected[0]:
                    assert re.search(rb'"' + re.escape(name.encode()) + rb' *"', data), (dest, tag, name)
                for name in expected[1]:
                    assert not re.search(rb'"' + re.escape(name.encode()) + rb' *"', data), (dest, tag, name)
        print(f"{family}-{mode}: {len(statuses)} DOS statuses and {len(checks)} payload/listing checks passed",
              flush=True)
