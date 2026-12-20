"""Compare stock and JiffyDOS LOAD or --save on C64/C128 or --plus4 (PAL or --ntsc)."""
import os
from pathlib import Path
import shutil
from statistics import median
import subprocess
import sys
import tempfile

save = "--save" in sys.argv
plus4 = "--plus4" in sys.argv

src = Path("vice/vice/src")
work = Path(tempfile.mkdtemp(prefix="1581-save-" if save else "1581-load-"))
print("Logs and disks:", work, flush=True)
payload = bytes(i*37 % 251 for i in range(4096))
prg = work/"payload"
prg.write_bytes(b"\0@" + payload)


def run(*args):
    subprocess.run(args, check=True, stdout=subprocess.DEVNULL, timeout=60)


run(src/"c1541", "-format", "bench,81", "d81", work/"cbm.d81", "-write", prg, "payload")
run("mkfs.fat", "-C", "-F", "12", work/"pc.img", "720")
run("mcopy", "-i", work/"pc.img", prg, "::PAYLOAD")
defines = ["-define", "PLUS4"] if plus4 else []
drivers = ("fat12-burst",) if plus4 else ("read-bench", "fat12-burst")
for name in drivers:
    run("java", "-jar", "tools/KickAss.jar", f"tests/{name}.asm", "-define", "SAVE_BENCH", *defines,
        "-odir", work, "-o", work/(name+".prg"))


def measure(host, ram, pc, jiffy):
    c64 = host == "C64"
    base = work/("pc.img" if pc else "cbm.d81")
    folder = work/f"{host}-{ram}-{base.stem}-{'jiffy' if jiffy else 'stock'}"
    folder.mkdir()
    disk = folder/base.name
    shutil.copyfile(base, disk)
    rom = Path("build")/("directory" if ram else "stock-ram")/"fat12"
    rom /= "JiffyDOS_1581-patched.bin" if jiffy else "1581-318045-02-patched.bin"
    options = ["-kernal", os.environ[host+"_KERNAL"]] if jiffy else []
    mode = b"U0>M2" if pc else b"U0>M0"
    if not c64:
        machine = src/("xplus4" if host == "PLUS4" else "x128")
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
    vector = "ffd8" if save else "ffd5"
    call = code.index(b"\x20\xd8\xff" if save else b"\x20\xd5\xff")
    after = int.from_bytes(code[:2], "little") + call - 2 + 3
    mon += [f"trace exec c:{vector}", f"trace exec c:{after:04x}"]
    check_cache = ram and not pc and not save
    if check_cache:
        mon.append("trace exec 8:ce7e")  # A = target cylinder before SEEK.
    if save:
        if c64:
            # Extend the C64 test SAVE from 256 to 4096 bytes.
            assert code[call-2:call] == b"\xa0\x41"
            mon.append(f"> {after-4:04x} 50")
        mon += ["bank ram", f'load "{prg}" 0', "bank cpu"]
    for i in range(6):
        if save:
            mon += [("> 1500 " if not c64 else "> c100 ") + "05 "+f"TEST{i}".encode().hex(" "),
                    "g 1420" if not c64 else "g c110"]
        else:
            mon += ["bank ram", "fill 4000 4fff ff", "bank cpu", "g "+entry,
                    "bank ram", f'bsave "{folder/str(i)}" 0 c:4000 c:4fff', "bank cpu"]
    if save and not pc:
        # Native SAVE can return before the directory track is on disk.
        # DUMP TRACK CACHE after the last timing, before detaching the D81.
        mon += [("> 1500" if not c64 else "> c100")+" 03 55 30 1c", "g 1300" if not c64 else "g c150"]
        if plus4:
            # Plus/4 JiffyDOS may return while the last directory write is pending.
            # Stay in the $1309 loop for another $80000 iterations after timing.
            mon += ["ignore 1 80000", "g 1309"]
    (folder/"commands").write_text("\n".join(mon+["quit", ""]))
    with (folder/"vice.log").open("w") as log:
        subprocess.run([machine, "-default", "-ntsc" if "--ntsc" in sys.argv else "-pal", "-warp", "+sound", "-directory", "vice/vice/data",
                        "-drive8type", "1581", "-drive8truedrive", "+trapdevice8",
                        ("-" if ram else "+")+"drive8ram2000", "-dos1581", rom, *options,
                        "-moncommands", folder/"commands", "-monlog", "-monlogname", folder/"monitor.log",
                        "-limitcycles", "180000000"], check=True, timeout=150, stdout=log, stderr=log)
    trace = (folder/"monitor.log").read_bytes()
    if not save:
        assert disk.read_bytes() == base.read_bytes()
    times = []
    for line in trace.splitlines():
        if line.startswith((f".C:{vector} ".encode(), f".C:{after:04x} ".encode())):
            if len(times) % 2:
                assert line.split()[-2].endswith(b"."), line
                if not save:
                    assert b"X:00 Y:50 " in line, line
            times.append(int(line.split()[-1]))
    assert len(times) == 12, folder
    if check_cache:
        # PAYLOAD fits on one track side outside the directory. After
        # the first LOAD both the directory and file should be cached.
        transfers = trace.split(b".C:ffd5 ")[1:]
        assert len(transfers) == 6 and b".8:ce7e " in transfers[0], folder
        assert all(b".8:ce7e " not in transfer for transfer in transfers[1:]), folder
    for i in range(6):
        result = folder/str(i)
        if save:
            if pc:
                run("mcopy", "-i", disk, f"::TEST{i}", result)
            else:
                run(src/"c1541", disk, "-read", f"test{i}", result)
        assert result.read_bytes() == (prg.read_bytes() if save else payload), (folder, i)
    if pc and save:
        run("fsck.fat", "-n", disk)
    cycles = [end-start for start, end in zip(times[::2], times[1::2])]
    print(folder.name, cycles, "median repeat", median(cycles[1:]), flush=True)


hosts = ("PLUS4",) if plus4 else ("C64", "C128")
for host in hosts:
    for ram in (0, 1):
        for pc in (False, True):
            for jiffy in (False, True):
                measure(host, ram, pc, jiffy)
