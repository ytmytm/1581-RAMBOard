"""Compare matched stock and JiffyDOS pairs on FAT12 and CBM disks in VICE."""
import os
from pathlib import Path
import shutil
from statistics import median
import subprocess
import tempfile

src = Path("vice/vice/src")
work = Path(tempfile.mkdtemp(prefix="1581-load-"))
print("Logs and disks:", work, flush=True)
payload = bytes(i*37 % 251 for i in range(4096))
prg = work/"payload"
prg.write_bytes(b"\0@" + payload)


def run(*args):
    subprocess.run(args, check=True, stdout=subprocess.DEVNULL, timeout=60)


run(src/"c1541", "-format", "bench,81", "d81", work/"cbm.d81", "-write", prg, "payload")
run("mkfs.fat", "-C", "-F", "12", work/"pc.img", "720")
run("mcopy", "-i", work/"pc.img", prg, "::PAYLOAD")
for name in ("read-bench", "fat12-burst"):
    run("java", "-jar", "tools/KickAss.jar", f"tests/{name}.asm", "-odir", work, "-o", work/(name+".prg"))


def measure(native, ram, pc, jiffy):
    host = "C128" if native else "C64"
    base = work/("pc.img" if pc else "cbm.d81")
    folder = work/f"{host}-{ram}-{base.stem}-{'jiffy' if jiffy else 'stock'}"
    folder.mkdir()
    disk = folder/base.name
    shutil.copyfile(base, disk)
    rom = Path("build")/("directory" if ram else "stock-ram")/"fat12"
    rom /= "JiffyDOS_1581-patched.bin" if jiffy else "1581-318045-02-patched.bin"
    options = ["-kernal", os.environ[host+"_KERNAL"]] if jiffy else []
    mode = b"U0>M2" if pc else b"U0>M0"
    if native:
        machine = src/"x128"
        options += ["-keybuf", "sys4864\n", "-initbreak", "reset"]
        driver = work/"fat12-burst.prg"
        mon = ["delete", "break 1300", "g", "delete", f'load "{driver}" 0', f'attach "{disk}" 8',
               "break c:1309", "> 14fe 00 01 05 "+mode.hex(" "), "g 1300",
               "> 14fe 00 01 07 "+b"PAYLOAD".hex(" ")]
        entry = "1303"
    else:
        machine = src/"x64sc"
        options += ["-8", disk, "-initbreak", "0xe5cd"]
        driver = work/"read-bench.prg"
        # Change SETLFS secondary address from 0 to 1, as on C128.
        assert driver.read_bytes()[10:15] == bytes.fromhex("a0 00 20 ba ff")
        mon = ["delete", f'load "{driver}" 0', "> c009 01", "break c003", "break c025",
               "> c100 05 "+mode.hex(" "), "g c150", "> c100 07 "+b"PAYLOAD".hex(" ")]
        entry = "c000"
    # Time just the KERNAL call, excluding mode selection and host setup.
    code = driver.read_bytes()
    after = int.from_bytes(code[:2], "little") + code.index(b"\x20\xd5\xff") - 2 + 3
    mon += ["trace exec c:ffd5", f"trace exec c:{after:04x}"]
    for i in range(6):
        mon += ["bank ram", "fill 4000 4fff ff", "bank cpu", "g "+entry,
                "bank ram", f'bsave "{folder/str(i)}" 0 c:4000 c:4fff', "bank cpu"]
    (folder/"commands").write_text("\n".join(mon+["quit", ""]))
    with (folder/"vice.log").open("w") as log:
        subprocess.run([machine, "-default", "-pal", "-warp", "+sound", "-directory", "vice/vice/data",
                        "-drive8type", "1581", "-drive8truedrive", "+trapdevice8",
                        ("-" if ram else "+")+"drive8ram2000", "-dos1581", rom, *options,
                        "-moncommands", folder/"commands", "-monlog", "-monlogname", folder/"monitor.log",
                        "-limitcycles", "110000000"], check=True, timeout=150, stdout=log, stderr=log)
    trace = (folder/"monitor.log").read_bytes()
    assert disk.read_bytes() == base.read_bytes()
    times = []
    for line in trace.splitlines():
        if line.startswith((b".C:ffd5 ", f".C:{after:04x} ".encode())):
            if len(times) % 2:
                assert b"X:00 Y:50 " in line and line.split()[-2].endswith(b"."), line
            times.append(int(line.split()[-1]))
    assert len(times) == 12, folder
    for i in range(6):
        assert (folder/str(i)).read_bytes() == payload, (folder, i)
    cycles = [end-start for start, end in zip(times[::2], times[1::2])]
    print(folder.name, cycles, "median repeat", median(cycles[1:]), flush=True)


for native in (False, True):
    for ram in (0, 1):
        for pc in (False, True):
            for jiffy in (False, True):
                measure(native, ram, pc, jiffy)
