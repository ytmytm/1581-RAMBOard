"""Start native C128 with an empty 1581 #9, then alternate writable and locked disks."""
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

ram = int(sys.argv[1])
rom = Path("build") / ("directory" if ram else "stock-ram") / "fat12"
rom /= "JiffyDOS_1581-patched.bin" if "jiffy" in sys.argv else "1581-318045-02-patched.bin"
assert ram in (0, 1) and rom.is_file()
work = Path(tempfile.mkdtemp(prefix="1581-media-"))
print(rom, work, flush=True)
payload = work/"payload"
payload.write_bytes(b"\0@" + bytes(range(256))*16)
base = work/"base.img"
subprocess.run(["mkfs.fat", "-C", "-F", "12", base, "720"], check=True)
subprocess.run(["mcopy", "-i", base, payload, "::TEST.PRG"], check=True)

# SYS stops at $3000. Four nested 256 x 256 delay loops take over 1.3 s
# in PAL VICE. Run them with no disk and again after each insertion.
mon = ["delete", "break 3000", "g", "> 3000 60",
       "> 3100 a9 04 a2 00 a0 00 88 d0 fd ca d0 f8 38 e9 01 d0 f3 4c 00 30"]
keys = "sys12288\n"
disks = [work/f"{i}.img" for i in range(3)]
for i, disk in enumerate(disks):
    shutil.copyfile(base, disk)
    if i:
        mon.append("detach 9")
    mon += ["g 3100", f'resset "AttachDevice9d0Readonly" "{i % 2}"',
            f'attach "{disk}" 9', "g 3100", "g", f'bsave "{work}/{i}.screen" 0 c:0400 c:07e7',
            "bank ram", f'bsave "{work}/{i}.data" 0 c:4000 c:4fff', "bank cpu"]
    keys += ('print chr$(147)\nopen15,9,15,"u0>m2":close15\n'
             'poke16384,99\nbload"test.prg",u9,b0,p16384\n'
             'bsave"out.prg",u9,b0,p16384 to p20480\nprint ds$\nsys12288\n')
(work/"commands").write_text("\n".join(mon+["quit", ""]))
kernal = os.getenv("C128_KERNAL")
with (work/"vice.log").open("w") as log:
    subprocess.run(["vice/vice/src/x128", "-default", "-pal", "-warp", "+sound",
                    "-directory", "vice/vice/data", "-drive8type", "0",
                    "-drive9type", "1581", "-drive9truedrive", "+trapdevice9",
                    ("-" if ram else "+")+"drive9ram2000", "-dos1581", rom,
                    *(["-kernal", kernal] if kernal else []),
                    "-keybuf", keys, "-initbreak", "reset", "-moncommands", work/"commands",
                    "-monlog", "-monlogname", work/"monitor.log", "-limitcycles", "180000000"],
                   stdout=log, stderr=log, timeout=180, check=True)
for i, disk in enumerate(disks):
    screen = bytes(c+64 if c < 32 else c for c in (work/f"{i}.screen").read_bytes())
    assert (work/f"{i}.data").read_bytes() == payload.read_bytes()[2:]
    assert b"?" not in screen and (b"26, WRITE PROTECT" if i == 1 else b"00, OK") in screen, screen
    if i == 1:
        assert disk.read_bytes() == base.read_bytes()
    else:
        assert subprocess.check_output(["mtype", "-i", disk, "::OUT.PRG"]) == payload.read_bytes()
        subprocess.run(["fsck.fat", "-n", disk], check=True)
print("C128 device 9 media changes OK")
