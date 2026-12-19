"""Exercise the actual JiffyDOS keyboard wedge on C64 and native C128."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile

ram = int(sys.argv[1])
rom = Path("build") / ("directory" if ram else "stock-ram") / "fat12/JiffyDOS_1581-patched.bin"
assert ram in (0, 1) and rom.is_file()
work = Path(tempfile.mkdtemp(prefix="1581-wedge-"))
print(rom, work, flush=True)
payload = work/"payload"
payload.write_bytes(b"\0@" + bytes(range(256))*16)

# VICE's escaped PETSCII $5f is the left-arrow SAVE command.
keys = '''sys12288
@#8
@u0>m2
@md:temp
@cd:temp
10 rem wedge ok
\\x5fhello.prg
@r:new.prg=hello.prg
@$
sys12288
new
print chr$(147)
/new.prg
list
sys12288
@s:new.prg
@cd:..
@rd:temp
%test.prg
sys12288
@#9
@u0>m2
@#8
@x9
*"test.prg"prg
@#9
@
@$
sys12288
'''
for machine, host in [("x64sc", "C64"), ("x128", "C128")]:
    folder = work/host
    folder.mkdir()
    args = ["vice/vice/src/"+machine, "-default", "-pal", "-warp", "+sound",
            "-directory", "vice/vice/data", "-kernal", os.environ[host+"_KERNAL"],
            "-dos1581", rom, "-keybuf", keys, "-initbreak", "reset"]
    mon = ["delete", "break 3000", "g", "> 3000 60"]
    for unit in (8, 9):
        disk = folder/f"{unit}.img"
        subprocess.run(["mkfs.fat", "-C", "-F", "12", disk, "720"], check=True)
        args += [f"-drive{unit}type", "1581", f"-drive{unit}truedrive", f"+trapdevice{unit}",
                 ("-" if ram else "+")+f"drive{unit}ram2000"]
        mon.append(f'attach "{disk}" {unit}')
    subprocess.run(["mcopy", "-i", folder/"8.img", payload, "::TEST.PRG"], check=True)
    for step in ("dir", "list", "data", "copy"):
        mon.append("g")
        if step == "data":
            mon += ["bank ram", f'bsave "{folder}/data" 0 c:4000 c:4fff', "bank cpu"]
        else:
            mon.append(f'bsave "{folder}/{step}" 0 c:0400 c:07e7')
    (folder/"commands").write_text("\n".join(mon+["quit", ""]))
    with (folder/"vice.log").open("w") as log:
        subprocess.run(args+["-moncommands", folder/"commands", "-monlog", "-monlogname",
                             folder/"monitor.log", "-limitcycles", "120000000"],
                       stdout=log, stderr=log, check=True, timeout=180)
    for step, text in [("dir", b'"NEW.PRG"'), ("list", b"10 REM WEDGE OK"), ("copy", b'"TEST.PRG"')]:
        screen = bytes(c+64 if c < 32 else c for c in (folder/step).read_bytes())
        assert b"?" not in screen and text in screen, screen
    assert (folder/"data").read_bytes() == payload.read_bytes()[2:]
    for unit in (8, 9):
        disk = folder/f"{unit}.img"
        assert subprocess.check_output(["mdir", "-b", "-i", disk, "::"]).lower().splitlines() == [b"::/test.prg"]
        assert subprocess.check_output(["mtype", "-i", disk, "::TEST.PRG"]) == payload.read_bytes()
        subprocess.run(["fsck.fat", "-n", disk], check=True)
    print(host, "wedge OK")
