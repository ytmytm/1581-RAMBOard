"""Run with python3 tests/random-read.py from the repository root."""
from pathlib import Path
import argparse
import random
import re
import shutil
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--game-image", type=Path, help="benchmark all PRGs in the Turrican II D81")
game = parser.parse_args().game_image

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


assemble(root / "tests/read-bench.asm", work, "-o", work / "bench.prg", *(["-define", "GAME_IMAGE"] if game else []))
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

def run_vice(rom, variant, image, monitor):
    script = work / "monitor"
    script.write_text("\n".join(monitor + ["quit", ""]))
    log = work / f"{variant}.mon"
    with (work / f"{variant}.log").open("w") as out:
        subprocess.run([root / "vice/vice/src/x64sc", "-default", "-pal", "-warp", "+sound",
                        "-directory", root / "vice/vice/data", "-drive8type", "1581",
                        "-drive8truedrive", "-drive8ram2000", "-dos1581", rom,
                        "-8", image, "-initbreak", "0xe5cd", "-moncommands", script,
                        "-monlog", "-monlogname", log, "-limitcycles", "1100000000"],
                       stdout=out, stderr=out, timeout=240, check=True)
    return log


def chain(raw, track, sector):
    seen = set()
    while track:
        assert 1 <= track <= 80 and 0 <= sector < 40 and (track, sector) not in seen
        seen.add((track, sector))
        start = ((track - 1) * 40 + sector) * 256
        block = raw[start:start + 256]
        yield (track, sector), block
        track, sector = block[:2]


if game:
    image = work / "game.d81"
    shutil.copyfile(game, image)
    raw = image.read_bytes()

    files = []
    for ts, block in chain(raw, *raw[39 * 40 * 256:39 * 40 * 256 + 2]):
        for offset in range(0, 256, 32):
            entry = block[offset:offset + 32]
            if entry[2] == 0x82:
                name = entry[5:21].rstrip(b"\xa0")
                sectors = list(chain(raw, *entry[3:5]))
                assert len(sectors) == int.from_bytes(entry[30:32], "little")
                prg = b"".join(b[2:] if b[0] else b[2:b[1]+1] for _, b in sectors)
                assert 0 < len(prg)-2 <= 0xa000-0x0800
                files.append((name, ts, prg[2:]))
    assert len(files) == 16
    startup, gameplay = files[:2], files[2:]
    assert [name for name, _, _ in startup] == [b"TURRICAN II", b"TURRICAN 2 INTRO"]
    random.Random(1581).shuffle(gameplay)
    files = startup + gameplay
    for variant, rom in roms.items():
        monitor = [f'load "{work}/bench.prg" 0', 'break c003']
        for i, (name, ts, data) in enumerate(files):
            monitor.extend([f"> c100 {len(name):02x} {name.hex(' ')}", "stopwatch reset",
                            "g c000", "stopwatch",
                            f'bsave "{work}/{variant}-{i}.bin" 0 0800 {0x800+len(data)-1:04x}'])
        log = run_vice(rom, variant, image, monitor)
        trace = log.read_bytes()
        times = re.findall(rb"^Stopwatch:\s+(\d+)", trace, re.M)
        ends = re.findall(rb"(?im)^\.C:c003 .* X:([0-9a-f]{2}) Y:([0-9a-f]{2})", trace)
        assert len(times) == len(ends) == len(files)
        for i, (name, ts, data) in enumerate(files):
            lo, hi = ends[i]
            assert int(hi + lo, 16) == 0x0800 + len(data), (variant, name)
            assert (work / f"{variant}-{i}.bin").read_bytes() == data, (variant, name)
            print(variant, name.decode(), ts, len(data), int(times[i]), sep="\t")
        print(f"{variant} startup: {sum(map(int, times[:len(startup)])):,}; "
              f"gameplay: {sum(map(int, times[len(startup):])):,}", flush=True)
    assert image.read_bytes() == raw
    raise SystemExit

# Measure one long PRG per eight directory entries. Include entries 20 and 40
# (one-based). The short filler PRGs keep all 160 entries on a single D81.
payload_size = 12 * 1024
rng = random.Random(1581)
order = [base + rng.randrange(8) for base in range(0, 160, 8)]
order[2], order[4] = 19, 39
rng.shuffle(order)
long_indices = set(order)
# Also keep each swapped pair the same size so both images have the same layout.
long_indices.update(i ^ 1 for i in order if i % 4 >= 2)


def check_layout(image, disk, expected):
    raw = image.read_bytes()

    entries = {}
    header = (40 - 1) * 40 * 256
    for ts, block in chain(raw, *raw[header:header + 2]):
        for offset in range(0, 256, 32):
            entry = block[offset:offset + 32]
            if entry[2] == 0x82:
                name = entry[5:21].rstrip(b"\xa0")
                assert re.fullmatch(rb"F[0-9]{3}", name)
                index = int(name[1:])
                entries[index] = (ts, entry)
    assert len(entries) == 160
    assert {entries[i][0] for i in order} == {(40, s) for s in range(3, 23)}
    for i in order:
        ts, entry = entries[i]
        blocks = list(chain(raw, *entry[3:5]))
        assert len(blocks) == int.from_bytes(entry[30:32], "little") == 49
        assert len({t for (t, _), _ in blocks}) >= 2
        assert {s // 20 for (_, s), _ in blocks} == {0, 1}
        data = b"".join(b[2:] if b[0] else b[2:b[1]+1] for _, b in blocks)
        assert data == b"\x00\x40" + expected[disk, i]
        if i in (19, 39):
            print(f"{disk} F{i:03}: directory {ts}, data {blocks[0][0]}..{blocks[-1][0]}, 49 blocks", flush=True)


expected = {}
for disk in "AB":
    args = []
    for slot in range(160):
        # Keep sizes matched by slot across images. On B swap adjacent names
        # in every second pair: stale directory pointers then load a wrong file.
        index = slot ^ 1 if disk == "B" and slot % 4 >= 2 else slot
        data = random.Random(f"{disk}/{index}").randbytes(payload_size if index in long_indices else 16)
        expected[disk, index] = data
        src = work / "fixture" / str(index)
        src.parent.mkdir(exist_ok=True)
        src.write_bytes(b"\x00\x40" + data)
        args.extend(["-write", src, f"f{index:03}"])
    subprocess.run([root / "vice/vice/src/c1541", "-format", f"disk{disk.lower()},81",
                    "d81", work / f"{disk}.d81", *args], check=True, stdout=subprocess.DEVNULL)

    check_layout(work / f"{disk}.d81", disk, expected)

for variant, rom in roms.items():
    monitor = [f'load "{work}/bench.prg" 0', 'break c003']
    checks = []
    def load(disk, index):
        name = f"F{index:03}".encode().hex(" ")
        dest = work / f"{variant}-{len(checks)}.bin"
        monitor.extend([f"> c100 04 {name}", "stopwatch reset", "g c000", "stopwatch",
                        f'bsave "{dest}" 0 4000 {0x4000 + payload_size - 1:04x}'])
        checks.append((dest, expected[disk, index]))
    for index in order:
        load("A", index)
    # Warm low and high directory sectors; first LOAD after each hot swap
    # repeats the last name. Exercise unchanged and changed file pointers.
    early, late = min(order), max(order)
    for disk, first, last in [("A", late, 19), ("B", 19, early), ("A", early, 39),
                              ("B", 39, late), ("A", late, early)]:
        if len(checks) > len(order):
            monitor.append(f'attach "{work}/{disk}.d81" 8')
        load(disk, first)
        load(disk, last)
    log = run_vice(rom, variant, work / "A.d81", monitor)
    for pos, (dest, data) in enumerate(checks):
        if dest.read_bytes() != data:
            raise ValueError(f"{variant}: incorrect LOAD #{pos + 1}, see {dest}")
    cycles = re.findall(rb"^Stopwatch:\s+(\d+)", log.read_bytes(), re.M)
    assert len(cycles) == len(checks)
    print(f"{variant}: {sum(map(int, cycles[:len(order)])):,} cycles for {len(order)} random LOADs; "
          f"{len(checks)} payloads verified", flush=True)
