"""Exercise both PC ROMs through the C64 KERNAL, on disposable disks only."""
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import sys

from fat12_burst import check_burst

work = Path(tempfile.mkdtemp(prefix="1581-fat12-"))
print("Logs and disks:", work, flush=True)
src = Path("vice/vice/src")
target = "jiffy" if "jiffy" in sys.argv else "all"
rom = "JiffyDOS_1581-patched.bin" if target == "jiffy" else "1581-318045-02-patched.bin"


def run(*args):
    subprocess.run(args, check=True, stdout=subprocess.DEVNULL, timeout=60)


# 2026-12-19 12:00:00 in the FAT little-endian time/date fields.
stamp = bytes.fromhex("00 60 93 5d")


def check_created(entry):
    assert entry[13:20] == b"\0" + stamp + stamp[2:], entry
    assert entry[22:26] == stamp, entry


def pet(name):
    """C64 mixed-case character set, within quoted directory names."""
    return bytes(c+128 if 65 <= c <= 90 else c-32 if 97 <= c <= 122 else c
                 for c in name.encode("ascii"))


def set_cluster(raw, cluster, value):
    shift = 4 * (cluster & 1)
    for start in (512, 2048):
        offset = start + cluster + cluster // 2
        pair = int.from_bytes(raw[offset:offset+2], "little")
        pair = (pair & ~(4095 << shift)) | (value << shift)
        raw[offset:offset+2] = pair.to_bytes(2, "little")


def disk(path):
    run("mkfs.fat", "-C", "-F", "12", path, "720")


run("java", "-jar", "tools/KickAss.jar", "tests/read-bench.asm", "-define", "FAT12_TEST", "-odir", work, "-o", work/"bench.prg")
basic = work/"channels.prg"
run("petcat", "-w2", "-o", basic, "--", "tests/fat12.bas")
base = work/"base.img"
disk(base)
payload = work/"data"
payload.write_bytes(b"\0@" + bytes(i * 37 % 251 for i in range(4096)))
run("mmd", "-i", base, "::GAMES", "::GAMES/SUB")
# Place the first data cluster at 341 (the FAT entry crosses a sector).
padding = work/"padding"
padding.write_bytes(bytes(337*1024))
run("mcopy", "-i", base, padding, "::PAD")
padding.write_bytes(bytes(1024))
for f in ("GAP", "HOLD"):
    run("mcopy", "-i", base, padding, "::"+f)
run("mdel", "-i", base, "::GAP")
run("mcopy", "-i", base, payload, "::GAMES/SUB/DEMO.PRG")
assert int.from_bytes(base.read_bytes()[512+511:512+513], "little") >> 4 == 343
# Force the first new allocation to cluster 682, the other split FAT entry.
padding.write_bytes(bytes(334*1024))
run("mcopy", "-i", base, padding, "::PAD2")
other = work/"swap.img"
disk(other)
run("mcopy", "-i", other, payload, "::OTHER.PRG")
# Force a non-contiguous link after the first cluster of DATA.PRG.
padding.write_bytes(bytes(1024))
run("mcopy", "-i", other, padding, "::HOLE")
run("mcopy", "-i", other, payload, "::PAPER.PDF")
run("mdel", "-i", other, "::HOLE")
seek_data = bytes(i % 251 for i in range(70000))
(work/"seek").write_bytes(seek_data)
run("mcopy", "-i", other, work/"seek", "::DATA.PRG")
run("mcopy", "-i", other, payload, "::DATA.USR")
# Two PC long names with the same prefix. The second crosses a sector.
for i in range(8):
    run("mcopy", "-i", other, padding, f"::FILL{i}")
long_pc = ["Shared name example A.txt", "Shared name example B.txt"]
for label in long_pc:
    padding.write_bytes(label[-5].encode())
    run("mcopy", "-i", other, padding, "::"+label)
# Twenty LFN slots followed by the short entry at slot $96.
run("mcopy", "-i", other, padding, "::" + "A"*251 + ".txt")
update = work/"update.prg"
run("petcat", "-w2", "-o", update, "--", "tests/fat12-update.bas")
cbm = work/"cbm.d81"
run(src/"c1541", "-format", "bench,81", "d81", cbm, "-write", payload, "payload")

second = work/"second.d81"
run(src/"c1541", "-format", "other,81", "d81", second, "-write", payload, "alternate")

# Leave a single free cluster. KEEP must survive a failed replacement.
almost = work/"almost.img"
disk(almost)
padding.write_bytes(bytes([0x55]) * (710*1024))
run("mcopy", "-i", almost, padding, "::PAD")
padding.write_bytes(bytes([0xaa]) * 1024)
run("mcopy", "-i", almost, padding, "::KEEP")

# Leave two slots in the root. A subdirectory can grow if a cluster is free.
slots = work/"slots.img"
disk(slots)
empty = work/"empty"
empty.mkdir()
files = [empty/f"F{i:03}" for i in range(109)]
for path in files:
    path.touch()
run("mcopy", "-i", slots, *files, "::")
for fixture, used in [(almost, 30), (slots, 29)]:
    run("mmd", "-i", fixture, "::SUB")
    # Dot entries occupy the other two slots in a new 1 KiB directory.
    run("mcopy", "-i", fixture, *files[:used], "::SUB/")
for name in ("full", "slots", "quick"):
    run("petcat", "-w2", "-o", work/(name+".prg"), "--", f"tests/fat12-{name}.bas")

for ram in (0, 1):
    out = work/str(ram)
    run("make", target, "PATCHES=1", "FAT12=1", "CACHE=directory", f"RAMBOARD={ram}", f"OUT={out}")
    # Covert Bitops Loader 3.06 probes these bytes in CBM mode.
    firmware = (out/rom).read_bytes()
    assert firmware[0xfea0-0x8000] == 0xff and firmware[0xa6e9-0x8000] == 0x38
    image = out/"pc.img"
    shutil.copyfile(base, image)
    mon = [f'load "{work}/bench.prg" 0', "break c003", "break c025", "break 8:807c"]

    def call(name, addr="c150", dump=None, size=4096):
        assert len(name) < 16
        mon.extend([f"> c100 {len(name):02x} " + name.encode().hex(" "), "g "+addr])
        if dump:
            mon.append(f'bsave "{out/dump}" 0 4000 {0x3fff+size:x}')

    call("U0>M2")
    call("$", "c000", "root", 182)
    call("CD/GAMES")
    call("CD:SUB")
    call("CD:_")
    call("$", "c000", "alias-parent", 122)
    call("CD/")
    call("$", "c000", "alias-root", 182)
    call("CD:GAMES")
    call("U0>M2")
    call("$", "c000", "remount", 182)
    call("CD:GAMES")
    call("CD:SUB")
    # A loader's identification probe must leave the current directory intact.
    for probe in ("UI", "UI\r", "U9"):
        call(probe)
        mon.append(f'bsave "{out/probe.encode().hex()}" 0 8:02d0 8:02f2')
    call("DEMO.PRG", "c180", "open", 4)
    call("DEMO.PRG", "c000", "read")
    call("D?M*", "c000", "repeat")
    # Change the existing SAVE harness end address from $4100 to $5000.
    bench = (work/"bench.prg").read_bytes()
    mon.append(f'> {0xbffe+bench.index(bytes.fromhex("a04120d8ff"))+1:x} 50')
    call("COPY.PRG", "c110")
    call("R:OUT=COPY.PRG")
    call("OUT", "c000", "saved")
    mon.append(f'> {0xbffe+bench.index(bytes.fromhex("a04120d8ff"))+1:x} 41')
    call("@0:OUT", "c110")
    call("TMP", "c110")
    call("S:TMP")
    call("CD:..")
    call("$", "c000", "parent", 152)
    call("CD_")
    call("$", "c000", "back", 182)
    mon.append(f'attach "{other}" 8')
    call("$", "c000", "swap", 572)
    mon.append(f'attach "{cbm}" 8')
    mon.append("trace exec 8:8ec5")
    call("U0>M0")
    mon.append(f'bsave "{out}/initialized" 0 8:0025 8:0025')
    call("PAYLOAD", "c000", "cbm")
    call("$", "c000", "before-swap", 94)
    mon.append(f'attach "{second}" 8')
    call("$", "c000", "after-swap", 94)
    # End on a deliberately mismatched FAT mirror. Error 74, no disk writes.
    broken = bytearray(base.read_bytes())
    broken[2048+511] ^= 16
    (out/"bad.img").write_bytes(broken)
    mon.append(f'attach "{out}/bad.img" 8')
    call("U0>M2")
    mon.append("quit")
    (out/"commands").write_text("\n".join(mon)+"\n")
    def emulate(logdir, image):
        with (logdir/"vice.log").open("w") as log:
            subprocess.run([src/"x64sc", "-default",
                            *(["-kernal", os.environ["C64_KERNAL"]] if "C64_KERNAL" in os.environ else []),
                            "-pal", "-warp", "+sound",
                            "-directory", "vice/vice/data", "-drive8type", "1581", "-drive8truedrive",
                            ("-" if ram else "+")+"drive8ram2000", "-dos1581", out/rom, "-8", image,
                            "-initbreak", "0xe5cd", "-moncommands", logdir/"commands", "-monlog",
                            "-monlogname", logdir/"monitor.log", "-limitcycles", "180000000"],
                           check=True, timeout=90, stdout=log, stderr=log)

    # Swap a mounted PC volume for a native 1581 disk. Try quick format
    # immediately, then repeat after a failed directory read.
    # Finally simulate a missed disk change by restoring the mounted
    # flag and clearing the change flag after the last failed command.
    quick = out/"quick"
    quick.mkdir()
    native = quick/"native.d81"
    shutil.copyfile(cbm, native)
    pc = quick/"pc.img"
    shutil.copyfile(base, pc)
    program = work/"quick.prg"
    end = 2047 + program.stat().st_size
    symbols = (out/"rampatch.sym").read_text()
    job_result = int(re.search(r"job=\$(\w+)", symbols)[1], 16) + 3
    (quick/"commands").write_text(f'''load "{program}" 0
> 002d {end%256:02x} {end//256:02x}
> c003 ea 60
delete
break c003
break a437
trace exec 8:807c
trace exec 8:{job_result:04x}
trace exec 8:c65a
trace exec 8:c733
trace exec 8:c3e6
> 0277 52 55 4e 0d
> 00c6 04
g
attach "{native}" 8
g c004
attach "{pc}" 8
g c004
attach "{native}" 8
g c004
> 8:051c 01
> 8:0025 00
g c004
bsave "{quick}/status" 0 c:4000 c:4005
quit
''')
    emulate(quick, pc)
    status = (quick/"status").read_bytes()
    # The 10-sector D81 can also fail at the controller before the
    # BPB is available. Require a real missing-header result for each 20.
    log = (quick/"monitor.log").read_bytes()
    assert status[:3:2] == bytes(2), status
    errors = status[1:2] + status[3:]
    assert 75 in errors and set(errors) <= {20, 75}, status
    assert errors.count(20) == len(re.findall(rb"\.8:%04x .*A:02 " % job_result, log)), status
    # No WD177x Write Sector or Write Track command, even on a retry.
    assert not re.search(rb"exec (c65a|c733|c3e6)\)", log)
    assert native.read_bytes() == cbm.read_bytes()
    assert pc.read_bytes() == base.read_bytes()
    print("Quick format rejected native 1581 disk OK", flush=True)

    # A failed mount must still allow an explicit quick format when
    # the BPB is intact. Test unequal FATs and identical invalid FATs.
    damaged = bytearray(base.read_bytes())
    damaged[512:7*512] = bytes(6*512)
    damaged[7*512:14*512] = b"\xff" * (7*512)
    for label, source in [("mirror", broken), ("headers", damaged)]:
        fmt = out/label
        fmt.mkdir()
        disk_copy = fmt/"damaged.img"
        disk_copy.write_bytes(source)
        mon = [f'load "{work}/bench.prg" 0', "break c003", "trace exec 8:807c"]
        call("U0>M2")
        call("N0:RECOVER")
        call("I")
        (fmt/"commands").write_text("\n".join(mon + ["quit", ""]))
        emulate(fmt, disk_copy)
        log = (fmt/"monitor.log").read_bytes()
        assert re.findall(rb"807c .*?A:(..)", log) == [b"74"], (label, log[-1200:])
        raw = disk_copy.read_bytes()
        assert raw[43:54] == b"RECOVER    "
        assert raw[512:2048] == raw[2048:3584] == b"\xf9\xff\xff" + bytes(1533)
        assert raw[7*512:7*512+12] == b"RECOVER    \x08"
        assert not any(raw[7*512+32:14*512])
        assert raw[14*512:] == source[14*512:]
        run("fsck.fat", "-n", disk_copy)
    print("Quick format rebuilt damaged FATs and root OK", flush=True)

    emulate(out, image)
    transcript = (out/"monitor.log").read_bytes()
    assert transcript.count(b"exec 807c)") == 1 and b"exec c025)" not in transcript
    assert b"A:74 " in transcript.split(b"exec 807c)")[-1]
    assert b"exec 8ec5)" in transcript and (out/"initialized").read_bytes() == b"\0"
    assert (out/"bad.img").read_bytes() == broken
    banner = (b"73,(C) 1989 JIFFYDOS 6.0 1581,00,00" if target == "jiffy"
              else b"73,COPYRIGHT CBM DOS V10 1581,00,00")
    for probe in ("UI", "UI\r", "U9"):
        assert (out/probe.encode().hex()).read_bytes() == banner, probe
    assert (out/"open").read_bytes() == payload.read_bytes()[:4]
    for dump in ("read", "repeat", "saved", "cbm"):
        assert (out/dump).read_bytes() == payload.read_bytes()[2:], dump
    root = (out/"root").read_bytes()
    parent = (out/"parent").read_bytes()
    assert (out/"alias-root").read_bytes() == root == (out/"remount").read_bytes()
    assert (out/"alias-parent").read_bytes()[:92] == parent[:92]
    assert root[4:29] == b'\x12"' + pet("PC FAT12").ljust(16) + b'" PC 12'
    assert parent[4:29] == b'\x12"' + pet("GAMES").ljust(16) + b'" PC 12'
    assert b'"."' not in parent and b'".."' in parent
    assert pet('"SUB"') in parent
    assert root[32:34] == bytes(2) and pet('"GAMES"') in root
    assert root[62:64] == (337).to_bytes(2, "little")
    expected = bytearray(root)
    # The replacement OUT consumes one cluster. Only BLOCKS FREE changes.
    expected[152:154] = (int.from_bytes(expected[152:154], "little") - 1).to_bytes(2, "little")
    assert expected == (out/"back").read_bytes()
    swapped = (out/"swap").read_bytes()
    assert pet('"OTHER.PRG"') in swapped
    assert pet('"Shared name ex#1"') in swapped and pet('"Shared name ex#2"') in swapped
    assert pet('"AAAAAAAAAAAAAA#3"') in swapped
    assert swapped[32:34] == bytes([5, 0]) and swapped[62:64] == bytes([69, 0])
    for filename, hint in [("DATA.PRG", b"PRG"), ("PAPER.PDF", b"SEQ"), ("DATA.USR", b"USR")]:
        assert pet('"'+filename+'"').ljust(19) + hint in swapped
    assert b"PAYLOAD" in (out/"before-swap").read_bytes()
    assert b"ALTERNATE" in (out/"after-swap").read_bytes()
    run("fsck.fat", "-n", image)
    raw = image.read_bytes()
    assert int.from_bytes(raw[1535:1537], "little") & 4095 == 0
    assert raw[512:2048] == raw[2048:3584]
    run("mcopy", "-i", image, "::GAMES/SUB/OUT", out/"export")
    assert (out/"export").read_bytes() == payload.read_bytes()[:258]
    listing = subprocess.check_output(["mdir", "-i", image, "::GAMES/SUB"])
    assert b"TMP" not in listing and b"COPY" not in listing
    # Run an actual BASIC program, including INPUT#, GET#, PRINT# and CLOSE.
    # Reclaim a lost chain spanning FAT sectors and a lost cycle. Keep
    # the bad sector marker and every byte outside the two FAT copies.
    validation = out/"validation"
    validation.mkdir()
    clean = bytearray(base.read_bytes())
    set_cluster(clean, 714, 0xff7)
    lost = clean.copy()
    for n, link in ((682, 683), (683, 0xfff), (699, 700), (700, 699)):
        set_cluster(lost, n, link)
    repair = validation/"repair.img"
    repair.write_bytes(lost)
    cross = lost.copy()
    hold = cross.index(b"HOLD       ", 7*512, 14*512)
    slot = next(i for i in range(7*512, 14*512, 32) if cross[i] == 0)
    cross[slot:slot+32] = cross[hold:hold+32]
    cross[slot:slot+4] = b"TWIN"
    parent_bad = lost.copy()
    parent_bad[14*512+58] = 2
    loop = lost.copy()
    set_cluster(loop, 3, 3)
    damaged = [cross, parent_bad, loop, broken]
    mon = [f'load "{work}/bench.prg" 0', "break c003", "break c025", "trace exec 8:807c"]
    call("U0>M2")
    call("CD:GAMES")
    call("V")
    call("$", "c000", "recovered", 182)
    call("V0")
    for n, bad in enumerate(damaged):
        path = validation/f"{n}.img"
        path.write_bytes(bad)
        mon.append(f'attach "{path}" 8')
        call("V")
    mon.append("quit")
    (validation/"commands").write_text("\n".join(mon)+"\n")
    emulate(validation, repair)
    log = (validation/"monitor.log").read_bytes()
    assert re.findall(rb"807c .*?A:(..)", log) == [b"71"]*3 + [b"74"], log[-1500:]
    assert b"exec c025)" not in log
    assert repair.read_bytes() == clean
    # One bad cluster reduces the original free count by one.
    assert (out/"recovered").read_bytes() == expected
    for n, bad in enumerate(damaged):
        assert (validation/f"{n}.img").read_bytes() == bad
    run("fsck.fat", "-n", repair)
    print("V and V0 OK", flush=True)

    def run_basic(label, basic, fixture=other):
        seq = out/label
        seq.mkdir()
        image = seq/"channels.img"
        shutil.copyfile(fixture, image)
        end = 2047 + basic.stat().st_size
        (seq/"commands").write_text(f'''load "{basic}" 0
> 002d {end%256:02x} {end//256:02x}
> c003 60
delete
break c003
break a437
trace exec 8:807c
> 0277 52 55 4e 0d
> 00c6 04
g
bsave "{seq}/results" 0 c:4000 c:4038
load "{work}/bench.prg" 0
> c100 01 24
g c000
bsave "{seq}/listing" 0 c:4000 c:43ff
quit
''')
        emulate(seq, image)
        results = (seq/"results").read_bytes()
        return seq, image, results

    seq, image, results = run_basic("full", work/"full.prg", almost)
    # Replacement runs out on byte 1025. LAST then fits exactly, but
    # append, new writes, SAVE, MD and growing a full subdirectory fail.
    assert results[:14] == bytes([0, 72, 0, 72, 72, 72, 72, 72, 0, 72, 0, 0, 1, 0]), results
    # M can overwrite on a full disk. After scratch, SAVE and both forms
    # of VERIFY succeed. Changing a REM byte must trigger BASIC error $1c.
    assert results[16:18] == bytes([1, ord("X")]), results
    assert re.search(rb"\.C:a437 .*X:1C ", (seq/"monitor.log").read_bytes())
    assert b"\0\0BLOCKS FREE." in (seq/"listing").read_bytes()
    run("fsck.fat", "-n", image)
    raw = image.read_bytes()
    expected = bytearray(almost.read_bytes())
    set_cluster(expected, 714, 0xfff)
    # Both FATs, all original entries and all previously allocated data.
    assert raw[:7*512+3*32] == expected[:7*512+3*32]
    assert raw[14*512:-1024] == expected[14*512:-1024]
    # OPEN publishes an empty VFAT file before the first data write.
    assert subprocess.check_output(["mdir", "-i", image, "-b", "::"]).splitlines() == [
        b"::/PAD", b"::/KEEP", b"::/SUB/", b"::/check.prg", b"::/Long File.txt"]
    for filename, data in [("check.prg", (work/"full.prg").read_bytes()), ("Long File.txt", b"")]:
        run("mcopy", "-i", image, "::"+filename, seq/filename)
        assert (seq/filename).read_bytes() == data
    print("Full volume and BASIC VERIFY OK", flush=True)

    seq, image, results = run_basic("slots", work/"slots.prg", slots)
    # Three slots needed with two left, no free slot, failed rename,
    # two needed with one left, then two free but nonadjacent slots.
    assert results[:17] == bytes([0, 72, 0, 72, 72, 1, 0, 72, 0, 1, 1, 72, 1, 0, 0, 0, 0]), results
    assert b"exec a437)" not in (seq/"monitor.log").read_bytes()
    run("fsck.fat", "-n", image)
    raw = image.read_bytes()
    assert raw[512:2048] == raw[2048:3584]
    untouched = slice(7*512+3*32, 7*512+110*32)
    assert raw[untouched] == slots.read_bytes()[untouched]
    # The same 14-character name fits after freeing adjacent entries in
    # the root, and across a cluster boundary when SUB grows.
    for prefix, data in [("", b"B"), ("SUB/", b"C")]:
        run("mcopy", "-i", image, "::"+prefix+"long name1.txt", seq/"export")
        assert (seq/"export").read_bytes() == data
        (seq/"export").unlink()
    listing = subprocess.check_output(["mdir", "-i", image, "-b", "::"]).splitlines()
    assert len(listing) == 110 and listing[-2:] == [b"::/one", b"::/two"]
    print("Full root, VFAT slots and subdirectory growth OK", flush=True)

    seq, image, results = run_basic("update", update)
    assert results[:11] == bytes([seek_data[1023], seek_data[1027]]) + b"XB!ABAB@M", results
    assert results[20] == 64
    assert results[32:50] == bytes(6) + bytes([50, 0, 0, 0, 0, 1, 0, 0, 1, 0, 0, 0]), results
    # M starts at byte 0. Seek using 1, 2 and 4 bytes, then reject a
    # nonzero fourth byte without moving the cursor.
    assert results[11:17] == bytes([0, 13, ord("X"), ord("A"), ord("B"), ord("U")]), results
    assert results[50:57] == bytes([0, 0, 0, 0, 50, 0, 0]), results
    expected = bytearray(seek_data + b"!+END.")
    expected[1] = ord("U")
    expected[1024:1027] = b"XYZ"
    expected[65535:65539] = b"ABCD"
    run("fsck.fat", "-n", image)
    # Merely reading through A must leave the entire PAPER.PDF entry intact.
    paper = 7*512 + 2*32
    assert image.read_bytes()[paper:paper+32] == other.read_bytes()[paper:paper+32]
    # DATA.PRG grows, FILL1 is overwritten without growth. Both keep creation time.
    for slot in (1, 5):
        offset = 7*512 + slot*32
        entry = image.read_bytes()[offset:offset+32]
        assert entry[13:18] == other.read_bytes()[offset+13:offset+18]
        assert entry[18:20] == stamp[2:] and entry[22:26] == stamp, entry
    for name, data in [("plain.TXT", b"N"), ("FILL0", bytes(1023)+b"123456"),
                       ("FILL1", bytes(511)+b"PQ"+bytes(511)),
                       ("DATA.PRG", expected), (long_pc[0], b"A1"),
                       ("PC RENAME.TXT", b"B"), ("MY DIRECTORY/LONG FILE 02.PRG", b"ABCDEF")]:
        run("mcopy", "-i", image, "::"+name, seq/"export")
        assert (seq/"export").read_bytes() == data, name
        (seq/"export").unlink()
    listing = subprocess.check_output(["mdir", "-i", image, "-b", "-/", "::"])
    directory = (seq/"listing").read_bytes()
    for spelling in ("MixEd.Bin", "plain.TXT", "My Directory", "pc rename.txt"):
        assert pet('"'+spelling+'"') in directory, spelling
        assert spelling.encode() in listing, spelling
    assert b"Long File 02.prg" in listing
    for removed in [b"A"*251, long_pc[1].encode(), b"long file 01.prg", b"another file", b"temporary dir"]:
        assert removed not in listing

    seq, image, results = run_basic("basic", basic)
    assert pet('"games"') in (seq/"listing").read_bytes()
    assert results[:10] == bytes([3, 42, ord("M"), 64, 0]) + b"0A1B" + bytes([71])
    # SEEK across sectors, fragmented clusters, 64 KiB, EOI and rewind.
    # The two out-of-range requests must leave the next byte untouched.
    offsets = (511, 512, 1024, 65549, 69999, 0, 3339, 3340, 3341)
    assert results[16:25] == bytes(seek_data[i] for i in offsets)
    assert results[26:35] == bytes(7) + bytes([50, 50])
    assert results[36:45] == bytes(4) + bytes([64]) + bytes(4)
    assert results[46:55] == payload.read_bytes()[:9]
    assert results[56] == seek_data[1]
    run("fsck.fat", "-n", image)
    raw = image.read_bytes()
    check_created(raw[7*512:7*512+32])  # Quick format volume label
    games = raw[7*512+32:7*512+64]
    check_created(games)
    start = (10 + 2*int.from_bytes(games[26:28], "little"))*512
    for slot in range(6):  # dot, dot-dot, HELLO.SEQ, EMPTY, SRC, COPY
        check_created(raw[start+32*slot:start+32*(slot+1)])
    for name, data in [("HELLO.SEQ", b"ABC,42\rMORE"), ("EMPTY", b""),
                       ("SRC", b"0123456789"*55), ("COPY", b"0123456789"*55+b"END")]:
        run("mcopy", "-i", image, "::GAMES/"+name, seq/name)
        assert (seq/name).read_bytes() == data
    assert b"TEMP" not in subprocess.check_output(["mdir", "-i", image, "::GAMES"])
    assert image.read_bytes()[43:54] == b"QUICK      "
    print(target, "RAMBOARD", ram, "OK", flush=True)

    check_burst(out, rom, ram, base, cbm, payload)

    if ram or target != "all":
        continue
    # A blank image has no valid BPB. Only an explicit N with ID formats it.
    fmt = out/"format"
    fmt.mkdir()
    image = fmt/"blank.img"
    image.write_bytes(bytes(737280))
    mon = [f'load "{work}/bench.prg" 0', "break c003", "trace exec 8:807c"]
    call("U0>M2")
    call("N0:INVALID")
    call("N0:PCDISK,81")
    call("$", "c000", "formatted", 62)
    (fmt/"commands").write_text("\n".join(mon + ["quit", ""]))
    emulate(fmt, image)
    assert (fmt/"monitor.log").read_bytes().count(b"A:75 ") == 2
    run("fsck.fat", "-n", image)
    raw = image.read_bytes()
    assert raw[43:54] == b"PCDISK     "
    check_created(raw[7*512:7*512+32])
    assert raw[512:2048] == raw[2048:3584]
    assert raw[14*512:] == bytes([0xe5]) * (1426*512)
    formatted = (out/"formatted").read_bytes()
    assert pet("PCDISK") in formatted and b"BLOCKS FREE." in formatted
    assert formatted[32:34] == (713).to_bytes(2, "little")
    print("Physical format OK", flush=True)

    # A drive-side loop calls the same ROM sector routine as file reads.
    # Tag each sector independently to detect swapped sides or off-by-one IDs.
    sectors = out/"sectors"
    sectors.mkdir()
    raw = bytearray(base.read_bytes())
    for n in range(7, 1440):
        raw[512*n:512*(n+1)] = n.to_bytes(2, "little") * 256
    image = sectors/"raw.img"
    image.write_bytes(raw)
    symbols = (out/"rampatch.sym").read_text()
    addr = int(re.search(r"readBuf=\$(\w+)", symbols)[1], 16)
    mon = [f'load "{work}/bench.prg" 0', "break c003"]
    call("U0>M2")
    mon.extend(["delete", "device 8:", f"> 05c0 20 {addr%256:02x} {addr//256:02x} 4c c0 05",
                "break 05c3", "break 807c"])
    for n in range(1440):
        mon.extend([f"> 0504 {n%256:02x} {n//256:02x}", "g 05c0",
                    f'bsave "{sectors/str(n)}" 0 0300 04ff'])
    (sectors/"commands").write_text("\n".join(mon + ["quit", ""]))
    emulate(sectors, image)
    for n in range(1440):
        assert (sectors/str(n)).read_bytes() == raw[512*n:512*(n+1)], n
    print("1440 physical sectors OK", flush=True)
