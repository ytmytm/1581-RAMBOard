"""Additional VICE tests. Run after building the requested FAT12 ROM."""
import os
import random
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

stress = "--stress" in sys.argv
ram = int(sys.argv[1])
rom = Path("build") / ("directory" if ram else "stock-ram") / "fat12"
rom /= "JiffyDOS_1581-patched.bin" if "jiffy" in sys.argv else "1581-318045-02-patched.bin"
assert ram in (0, 1) and rom.is_file(), rom
work = Path(tempfile.mkdtemp(prefix="1581-edge-"))
print(rom, work, flush=True)
base = work/"pc.img"
data = b"\0@" + bytes(i*37 % 251 for i in range(4096))


def run(*args):
    subprocess.run(args, check=True, stdout=subprocess.DEVNULL, timeout=60)


def add(name, contents):
    (work/"data").write_bytes(contents)
    run("mcopy", "-i", base, work/"data", "::"+name)


def emulate(label, commands, ro=False, keys=None):
    folder = work/label
    folder.mkdir()
    disk = folder/"copy.img"
    shutil.copyfile(base, disk)
    (folder/"commands").write_text(commands.replace("@OUT", str(folder)).replace("@IMG", str(disk))+"\nquit\n")
    src = Path("vice/vice/src")
    if keys:
        machine = src/"x128"
        options = ["-keybuf", keys, "-initbreak", "reset"]
    else:
        machine = src/"x64sc"
        options = ["-attach8ro" if ro else "-attach8rw", "-8", disk, "-initbreak", "0xe5cd"]
    kernal = os.getenv("C128_KERNAL" if keys else "C64_KERNAL")
    if kernal:
        options.extend(["-kernal", kernal])
    with (folder/"vice.log").open("w") as log:
        subprocess.run([machine, "-default", "-pal", "-warp", "+sound", "-directory", "vice/vice/data",
                        "-drive8type", "1581", "-drive8truedrive", "+trapdevice8",
                        ("-" if ram else "+")+"drive8ram2000", "-dos1581", rom, *options,
                        "-moncommands", folder/"commands", "-monlog", "-monlogname", folder/"monitor.log",
                        "-limitcycles", "2400000000" if stress else "180000000"],
                       check=True, stdout=log, stderr=log, timeout=1500 if stress else 180)
    if ro:
        assert disk.read_bytes() == base.read_bytes()
    print(label, flush=True)
    return folder


def basic(label, lines, expected, ro=False):
    source = work/(label+".bas")
    program = work/(label+".prg")
    with source.open("w") as f:
        print('10 open15,8,15,"u0>m2":gosub5000', file=f)
        for i, line in enumerate(lines, 11):
            print(i, line+":gosub5000", file=f)
        print("4000 close15:sys49155", file=f)
        print("5000 input#15,e,m$,t,s:poke50176+i,e:i=i+1:return", file=f)
    run("petcat", "-w2", "-o", program, "--", source)
    # The long BASIC program extends beyond $4000. Keep results at $c400.
    end = 2047 + program.stat().st_size
    folder = emulate(label, f'''load "{program}" 0
> 002d {end%256:02x} {end//256:02x}
> c003 60
delete
break c003
break a437
trace exec 8:807c
> 0277 52 55 4e 0d
> 00c6 04
g
bsave "@OUT/status" 0 c:c400 c:c5ff
load "{work}/bench.prg" 0
> c100 01 24
g c000
bsave "@OUT/dir" 0 c:4000 c:47ff''', ro)
    assert b"exec a437)" not in (folder/"monitor.log").read_bytes()
    status = (folder/"status").read_bytes()
    assert status[:len(lines)+1] == bytes([0]+expected), status[:len(lines)+1]
    return folder


run("mkfs.fat", "-C", "-F", "12", base, "720")
add("TEST.PRG", data)
add("LOCK.PRG", data[:24])
add("HIDDEN.TXT", b"HELLO")
run("mmd", "-i", base, "::SUB")
run("mattrib", "-i", base, "+r", "::LOCK.PRG")
run("mattrib", "-i", base, "-a", "+s", "+h", "::HIDDEN.TXT")
for asm, name in [("read-bench", "bench"), ("fat12-burst", "host")]:
    run("java", "-jar", "tools/KickAss.jar", f"tests/{asm}.asm", "-define", "FAT12_TEST",
        "-odir", work, "-o", work/(name+".prg"))

# Hit the KERNAL STOP scan after at least 257 bytes, set STKEY for
# one poll and retry the same LOAD immediately, without an I command.
for native in (False, True):
    if native:
        start = f'''delete
break 1300
g
delete
load "{work}/host.prg" 0
attach "@IMG" 8
break c:1309
> 14fe 00 01 05 55 30 3e 4d 32
g 1300
> 14fe 00 01 08 54 45 53 54 2e 50 52 47'''
        entry = "1303"
    else:
        start = f'''delete
load "{work}/bench.prg" 0
break c003
break c025
> c100 05 55 30 3e 4d 32
g c150
> c100 08 54 45 53 54 2e 50 52 47'''
        entry = "c000"
    # The C64 JiffyDOS fast loader never polls $FFE1 during a block
    # transfer. Set STKEY mid-file and verify completion on this path.
    if (not native and "jiffy" in sys.argv and "C64_KERNAL" in os.environ
            and b"JIFFYDOS" in Path(os.environ["C64_KERNAL"]).read_bytes()):
        folder = emulate("fast64", start+"""
break store c:4100
trace exec 8:e331
g c000
disable 3
> 0091 7f
break c:ffe1
g
bsave "@OUT/all" 0 c:4000 c:4fff""")
        trace = (folder/"monitor.log").read_bytes()
        assert b"exec ffe1)" not in trace and b"exec c025)" not in trace
        # Initial page after the load address, 15 full pages, two bytes.
        indices = re.findall(rb"\.8:e331 .* Y:(..) ", trace)
        assert indices == [b"02"] + [b"00"]*15 + [b"FE"], indices
        assert (folder/"all").read_bytes() == data[2:]
        assert (folder/"copy.img").read_bytes() == base.read_bytes()
        # Include the PRG header in the file lengths. Check the returned
        # address as well as the bytes on both sides of page/sector ends.
        original = base.read_bytes()
        commands = [start]
        lengths = (3, 255, 256, 257, 258, 511, 512, 513, 514, 1023, 1024, 1025)
        for size in lengths:
            name = f"B{size}"
            add(name, data[:size])
            commands += [f"> c100 {len(name):02x} "+name.encode().hex(" "),
                         "fill 4000 43ff ff", "g c000", f'bsave "@OUT/{size}" 0 c:4000 c:43ff']
        folder = emulate("ends64", "\n".join(commands))
        trace = (folder/"monitor.log").read_bytes()
        ends = re.findall(rb"\.C:c003 .* X:(..) Y:(..) ", trace)[1:]
        assert [int(y+x, 16) for x, y in ends] == [0x4000+n-2 for n in lengths]
        for size in lengths:
            assert (folder/str(size)).read_bytes() == data[2:size].ljust(1024, b"\xff"), size
        assert (folder/"copy.img").read_bytes() == base.read_bytes()
        base.write_bytes(original)
        continue
    folder = emulate("stop128" if native else "stop64", start+f'''
break store c:4100
g {entry}
disable {2 if native else 3}
break c:ffe1
g
disable {3 if native else 4}
> 0091 7f
g
> 0091 ff
bank ram
bsave "@OUT/part" 0 c:4000 c:4fff
bsave "@OUT/abort" 0 c:1600 c:1603
bank cpu
g {entry}
bank ram
bsave "@OUT/all" 0 c:4000 c:4fff''', keys="sys4864\n" if native else None)
    if native:
        result = (folder/"abort").read_bytes()
        assert result[0] == 0 and result[3] & 1
    else:
        assert re.search(rb"\.C:c025 .*A:00 ", (folder/"monitor.log").read_bytes())
    part = (folder/"part").read_bytes()
    assert part[:257] == data[2:259] and part != data[2:]
    assert (folder/"all").read_bytes() == data[2:]
    assert (folder/"copy.img").read_bytes() == base.read_bytes()

# SAVE includes the two address bytes. End on a sector boundary, then
# replace the file across a cluster boundary. Check the on-disk bytes
# immediately after CLOSE, without a later LOAD or explicit cache dump.
bench = work/"bench.prg"
end_addr = 0xbffe + bench.read_bytes().index(bytes.fromhex("a0 41 20 d8 ff")) + 1
(work/"payload").write_bytes(data)
for name, length in [("EXACT", 512), ("@0:TEST.PRG", 1025)]:
    folder = emulate(f"save{length}", f'''delete
load "{bench}" 0
load "{work}/payload" 0
break c003
trace exec 8:807c
> c100 05 55 30 3e 4d 32
g c150
> c100 {len(name):02x} {name.encode().hex(" ")}
> {end_addr-2:x} {(length-2)%256:02x}
> {end_addr:x} {0x40+(length-2)//256:02x}
g c110
bsave "@OUT/dirty" 0 8:0087 8:0087''')
    assert not (folder/"dirty").read_bytes()[0] & 0x80
    assert b"exec 807c)" not in (folder/"monitor.log").read_bytes()
    disk = folder/"copy.img"
    assert subprocess.check_output(["mtype", "-i", disk, "::"+name.split(":")[-1]]) == data[:length]
    run("fsck.fat", "-n", disk)

basic("protected", ['save"new.prg",8', 'save"@0:test.prg",8', 'print#15,"r:new=test.prg"',
                    'print#15,"s:test.prg"', 'print#15,"md:abc"', 'print#15,"rd:sub"',
                    'print#15,"v"', 'print#15,"n:erase"', 'print#15,"n:erase,81"', 'print#15,"i"'],
      [26]*6+[0, 26, 26, 0], ro=True)
folder = basic("attributes", ['save"@0:lock.prg",8', 'print#15,"r:new=lock.prg"', 'print#15,"s:lock.prg"',
                              'open2,8,2,"lock.prg,a":close2', 'open2,8,2,"lock.prg,m":close2',
                              'open2,8,2,"hidden.txt,a":print#2,"!";:close2', 'save"new.prg",8'],
               [26]*5+[0, 0])
listing = (folder/"dir").read_bytes()
assert listing.count(b"PRG<") == 1 and b"*" not in listing[:180]
root = (folder/"copy.img").read_bytes()[3584:3744]
assert root[11::32] == bytes([32, 33, 6, 16, 0])
assert subprocess.check_output(["mtype", "-i", folder/"copy.img", "::HIDDEN.TXT"]) == b"HELLO!"

folder = emulate("basic7", '''delete
break 1300
g
delete
> 1300 60
attach "@IMG" 8
> 3000 60
break c:3000
g
bsave "@OUT/screen" 0 c:0400 c:07e7
g
bsave "@OUT/list" 0 c:0400 c:07e7''', keys='''sys4864
open15,8,15,"u0>m2":close15
10 rem abc
dsave"native.prg"
new
dload"native.prg"
list
bload"test.prg",b0,p16384
bsave"out.bin",b0,p16384 to p20480
sys12288
directory
sys12288
''')


def screen(name):
    return bytes(c+64 if c < 32 else c for c in (folder/name).read_bytes())


assert b"10 REM ABC" in screen("screen")
assert b'"NATIVE.PRG"' in screen("list") and b"PRG<" in screen("list")
assert subprocess.check_output(["mtype", "-i", folder/"copy.img", "::out.bin"]) == data
run("fsck.fat", "-n", folder/"copy.img")

# Replay a deterministic series of edits against a byte-string model.
rng = random.Random(1581)
files = {}
lines = []
expected = []
for i in range(320 if stress else 40):
    op = rng.choice("amrsw") if files else "w"
    new = f"f{i}.bin"
    old = rng.choice(sorted(files)) if files else None
    if op == "r":
        line = f'print#15,"r:{new}={old}"'
        files[new] = files.pop(old)
    elif op == "s":
        line = f'print#15,"s:{old}"'
        del files[old]
    else:
        name = new if op == "w" else old
        before = files.get(name, b"")
        offset = rng.randrange(len(before)+1) if op == "m" else len(before)
        line = f'open2,8,2,"{name},{op}":'
        if op == "m":
            line += f'print#15,"p"chr$(2)chr$({offset})chr$(0)chr$(0):'
        value = "".join(rng.choices("abcde01234", k=rng.randrange(1, 28)))
        line += f'print#2,"{value}";:close2'
        files[name] = before[:offset]+value.upper().encode()+before[offset+len(value):]
    lines.append(line)
    expected.append(int(op == "s"))
image = basic("random", lines, expected)/"copy.img"
run("fsck.fat", "-n", image)
names = subprocess.check_output(["mdir", "-b", "-i", image, "::*.bin"]).decode().splitlines()
assert {s.split("/")[-1].lower() for s in names} == set(files)
for name, contents in files.items():
    assert subprocess.check_output(["mtype", "-i", image, "::"+name]) == contents, name

run("mmd", "-i", base, "::COLLIDE")
lines = ['print#15,"cd:collide"']
aliases = []
probes = [1, 9, 10, 35, 36, 40]
for i in range(1, 41):
    add(f"COLLIDE/abcdefghijklmnop long {i:02}.txt", bytes([i])+b"OK!")
    suffix = ("1" if i >= 36 else "")+"0123456789abcdefghijklmnopqrstuvwxyz"[i % 36]
    name = "abcdefghijklmn"[:15-len(suffix)]+"#"+suffix
    aliases.append(name.upper().encode())
    if i in probes:
        lines.append(f'open2,8,2,"{name},r":get#2,x$:poke50432+{probes.index(i)},asc(x$+chr$(0)):close2')
folder = basic("collisions", lines, [0]*len(lines))
assert (folder/"status").read_bytes()[256:262] == bytes(probes)
names = re.findall(b'"([^"]+)"', (folder/"dir").read_bytes())
assert [bytes(c & 127 for c in s) for s in names[-40:]] == aliases
assert (folder/"copy.img").read_bytes() == base.read_bytes()

# Test all secondary addresses, including a full set of open channels.
lines = [f'open2,8,{sa},"test.prg,r":get#2,a$:close2' for sa in range(15)]
expected = [0]*len(lines)
lines += ['open2,8,2,"test.prg,r"', 'open3,8,3,"lock.prg,r"', 'open4,8,14,"hidden.txt,r"',
          'open5,8,13,"out.seq,w"', 'open6,8,6,"test.prg,r"', 'close6:close3',
          'open6,8,6,"lock.prg,r"', 'get#4,a$:print#5,a$;:close5:close2:close4:close6']
folder = basic("channels", lines, expected+[0, 0, 0, 0, 70, 0, 0, 0])
assert subprocess.check_output(["mtype", "-i", folder/"copy.img", "::out.seq"]) == b"H"

# A literal 16-character name on the PC can look like a shortened name.
run("mmd", "-i", base, "::HASH")
add("HASH/abcdefghijklmnop long.txt", b"FIRST")
add("HASH/abcdefghijklmn#1", b"SECOND")
add("HASH/literal#1.txt", b"THIRD")
folder = basic("hash", ['print#15,"cd:hash"',
                        'open2,8,2,"abcdefghijklmn#1,r":get#2,a$:poke50432,asc(a$):close2',
                        'open2,8,2,"literal#1.txt,r":get#2,a$:poke50433,asc(a$):close2'], [0]*3)
assert (folder/"status").read_bytes()[256:258] == b"FT"
assert (folder/"copy.img").read_bytes() == base.read_bytes()
print("OK", flush=True)
