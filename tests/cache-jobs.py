"""Check the 16 KiB job filter in VICE before the controller executes each job."""
from pathlib import Path
import re
import subprocess
import sys
import tempfile

work = Path(tempfile.mkdtemp(prefix="1581-jobs-"))
print("Monitor logs:", work, flush=True)
src = Path("vice/vice/src")
subprocess.run(["java", "-jar", "tools/KickAss.jar", "tests/read-bench.asm",
                "-odir", work, "-o", work/"bench.prg"], check=True, stdout=subprocess.DEVNULL)
subprocess.run([src/"c1541", "-format", "jobs,81", "d81", work/"test.d81"], check=True)

# Park the host after LOAD "$". Re-enter the actual scanner hook with job
# slot 6 and stop at the ROM's T/S translation prologue, before any I/O.
mon = [f'load "{work}/bench.prg" 0', "break c003", "g c000", "delete",
       "r pc=c025", "device 8:", "break c0e1"]
cases = []
tags = "28 05 28 28"
empty = "00 00 00 00"


def check(job, expected, track=39, dirty=0x80):
    mon.extend([f"> 3f00 {tags}", f"> 0008 {job:02x}", f"> 0017 {track:02x} 03",
                f"> 0095 {track-1:02x}", f"> 0087 {dirty:02x}",
                f"r a={job:02x},y=06", "g c0de", "m 3f00 3f03"])
    cases.append((job, expected))


for code in bytes.fromhex("80 84 86 88 8a 8c 92 94 96 98 9a 9c a4 a8 aa b0 b2 b6 b8"):
    check(code, tags)
for code in bytes.fromhex("82 8e 9e a0 a6 ac b4 c0 d0 e0 f0"):
    check(code, empty)
check(0x90, tags)
check(0x90, "28 05 28 00", 40)
check(0xa2, tags)
check(0xa2, tags, 40, dirty=0)
check(0xa2, "00 05 00 00", 40)
check(0xa2, "28 00 28 28", 5)
(work/"monitor").write_text("\n".join(mon + ["quit", ""]))

for index, rom in enumerate(sys.argv[1:] or ["build/directory/1581-318045-02-patched.bin"]):
    assert Path(rom).is_file(), rom
    log = work/(str(index) + ".mon")
    with log.with_suffix(".log").open("w") as out:
        subprocess.run([src/"x64sc", "-default", "-pal", "-warp", "+sound", "-directory",
                        "vice/vice/data", "-drive8type", "1581", "-drive8truedrive",
                        "-drive8ram2000", "-dos1581", Path(rom).resolve(), "-8", work/"test.d81",
                        "-initbreak", "0xe5cd", "-moncommands", work/"monitor", "-monlog",
                        "-monlogname", log, "-limitcycles", "9000000"],
                       stdout=out, stderr=subprocess.STDOUT, check=True, timeout=30)
    actual = re.findall(r"^\.8:c0e1 .* X:(..) Y:06 .*\n>8:3f00  (.{11})",
                        log.read_text(errors="replace"), re.M)
    assert len(actual) == len(cases), (rom, len(actual))
    for (job, expected), (opcode, result) in zip(cases, actual):
        assert (int(opcode, 16), result) == (job, expected), (rom, hex(job), expected, result)
    print(rom, len(cases), "job checks passed")
