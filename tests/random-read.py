"""Run with python3 tests/random-read.py from the repository root."""
from pathlib import Path
import random
import re
import subprocess
import tempfile

root = Path.cwd()
work = Path(tempfile.mkdtemp(prefix="1581-random-"))
print(f"Fixtures and monitor logs: {work}", flush=True)
jar = root / "tools/KickAss.jar"
stock = root / "rom/1581-rom.318045-02.bin"
roms = {"stock": stock}


def assemble(src, out, *args):
    out.mkdir(exist_ok=True)
    subprocess.run(["java", "-jar", jar, src, "-odir", out, *args], check=True,
                   stdout=subprocess.DEVNULL)


assemble(root / "tests/read-bench.asm", work, "-o", work / "bench.prg")
for variant in ["cylinder", "directory", "combined"]:
    out = work / variant
    out.mkdir()
    src = root / "rampatch.asm"
    if variant == "cylinder":
        # Last committed cylinder-only source, before directory caching.
        src = out / "rampatch.asm"
        src.write_bytes(subprocess.check_output(["git", "show", "9707692:rampatch.asm"]))
        (out / "rom").symlink_to(stock.parent)
    assemble(src, out, *(["-define", "FULL_CYLINDER"] if variant == "combined" else []))
    roms[variant] = out / "1581-318045-02-patched.bin"

expected = {}
for disk in "AB":
    args = []
    for slot in range(160):
        # Equal-size files give identical geometry. On B swap adjacent names
        # in every second pair: stale directory pointers then load a wrong file.
        index = slot ^ 1 if disk == "B" and slot % 4 >= 2 else slot
        data = random.Random(f"{disk}/{index}").randbytes(512)
        expected[disk, index] = data
        src = work / "fixture" / str(index)
        src.parent.mkdir(exist_ok=True)
        src.write_bytes(b"\x00\x40" + data)
        args.extend(["-write", src, f"f{index:03}"])
    subprocess.run([root / "vice/vice/src/c1541", "-format", f"disk{disk.lower()},81",
                    "d81", work / f"{disk}.d81", *args], check=True, stdout=subprocess.DEVNULL)

order = random.Random(1581).sample(range(160), 32)
for variant, rom in roms.items():
    monitor = [f'load "{work}/bench.prg" 0', 'break c003']
    checks = []
    def load(disk, index):
        name = f"F{index:03}".encode().hex(" ")
        dest = work / f"{variant}-{len(checks)}.bin"
        monitor.extend([f"> c100 04 {name}", "stopwatch reset", "g c000", "stopwatch",
                        f'bsave "{dest}" 0 4000 41ff'])
        checks.append((dest, expected[disk, index]))
    for index in order:
        load("A", index)
    # Warm low and high directory sectors; first LOAD after each hot swap
    # repeats the last name. Exercise unchanged and changed file pointers.
    for disk, first, last in [("A", 159, 3), ("B", 3, 156), ("A", 156, 158),
                              ("B", 158, 0), ("A", 0, 159)]:
        if len(checks) > len(order):
            monitor.append(f'attach "{work}/{disk}.d81" 8')
        load(disk, first)
        load(disk, last)
    script = work / "monitor"
    script.write_text("\n".join(monitor + ["quit", ""]))
    log = work / f"{variant}.mon"
    with (work / f"{variant}.log").open("w") as out:
        subprocess.run([root / "vice/vice/src/x64sc", "-default", "-pal", "-warp", "+sound",
                        "-directory", root / "vice/vice/data", "-drive8type", "1581",
                        "-drive8truedrive", "-drive8ram2000", "-dos1581", rom,
                        "-8", work / "A.d81", "-initbreak", "0xe5cd", "-moncommands", script,
                        "-monlog", "-monlogname", log, "-limitcycles", "350000000"],
                       stdout=out, stderr=out, timeout=120, check=True)
    for pos, (dest, data) in enumerate(checks):
        if dest.read_bytes() != data:
            raise ValueError(f"{variant}: incorrect LOAD #{pos + 1}, see {dest}")
    cycles = re.findall(rb"^Stopwatch:\s+(\d+)", log.read_bytes(), re.M)
    assert len(cycles) == len(checks)
    print(f"{variant}: {sum(map(int, cycles[:len(order)])):,} cycles for {len(order)} random LOADs; "
          f"{len(checks)} payloads verified", flush=True)
