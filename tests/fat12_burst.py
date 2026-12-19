"""Native C128 KERNAL LOAD and raw burst comparison with an unmodified 1581."""
import os
from pathlib import Path
import shutil
import subprocess


def check_burst(out, rom, ram, base, cbm, payload):
    src = Path("vice/vice/src")
    original = "JiffyDOS_1581.bin" if rom.startswith("Jiffy") else "1581-rom.318045-02.bin"
    host = out/"host.prg"
    subprocess.run(["java", "-jar", "tools/KickAss.jar", "tests/fat12-burst.asm",
                    "-odir", out, "-o", host], check=True, stdout=subprocess.DEVNULL)
    image = out/"burst.img"
    shutil.copyfile(base, image)
    data = payload.read_bytes()
    # Total PRG length, including load address. Test both sides of the
    # last-block boundary and the single-block address adjustment.
    for n in (2, 3, 254, 255, 508):
        file = out/f"B{n}"
        file.write_bytes(data[:n])
        subprocess.run(["mcopy", "-i", image, file, "::"], check=True)
    raw = image.read_bytes()

    for patched in (False, True):
        folder = out/("burst" if patched else "factory")
        folder.mkdir()
        image.write_bytes(raw)
        disk = folder/"test.d81"
        shutil.copyfile(cbm, disk)
        mon = ["delete", "break 1300", "g", "delete", f'load "{host}" 0',
               f'attach "{disk}" 8', "break c:1309", "trace exec 8:b8d5",
               "trace exec 8:bc01", "trace exec 8:be06", "trace exec 8:bb11", "trace exec 8:807c"]
        if patched:
            mon.append("trace exec 8:c865")
        expected = {}

        def call(name, entry, tag, status=0, size=1, sa=1, verify=0):
            mon.extend([f"> 14fe {verify:02x} {sa:02x} {len(name):02x} " + name.encode().hex(" "),
                        "g "+entry, f'bsave "{folder}/s-{tag}" 0 c:1600 c:{0x15ff+size:x}'])
            expected[tag] = status

        def load(name, tag, count, sa=1, verify=0):
            call(name, "1303", tag, 0 if count else 4, 4, sa, verify)
            if count:
                mon.extend(["bank ram", f'bsave "{folder}/{tag}" 0 c:4000 c:{0x3fff+count:x}', "bank cpu"])

        load("PAYLOAD", "cbm", 4096)
        mon.append(f'attach "{image}" 8')
        if patched:
            call("U0>M2", "1300", "pc", None)
            mon.append("trace exec 8:aa3c")
            call("U0>V1", "1300", "utility", None)
        call("U0\x0a", "1306", "query", None, 7)
        for side in (0, 1):
            call("U0"+chr(16 if not side else 0)+"\x00\x01\x01", "1306", f"read{side}", None)
            mon.append(f'bsave "{folder}/side{side}" 0 c:1700 c:18ff')
        # Write the last sector. Stock needs DUMP TRACK CACHE, while
        # the PC ROM must also drain it on the next file LOAD alone.
        call("U0\x02\x4f\x09\x01", "1306", "write", None)
        if not patched:
            call("U0\x1c", "1306", "flush", None)
        if patched:
            for n in (3, 254, 255, 508):
                load(f"B{n}", str(n), n-2)
            call("CD:GAMES", "1300", "games", None)
            call("CD:SUB", "1300", "sub", None)
            load("DEMO.PRG", "file", 4096)
            load("DEMO.PRG", "verify", 4096, verify=1)
            load("D?M*", "wild", 4096, sa=0)
            call("I", "1300", "init", None)
            # After a failed LOAD the C128 can retry the next file via
            # regular IEC. A two-byte PRG must fail on either path.
            load("MISSING", "missing", 0)
            load("B2", "short", 0)
            load("B255", "retry", 253)
            load("$", "directory", 92, sa=0)
        (folder/"commands").write_text("\n".join(mon+["quit", ""]))
        with (folder/"vice.log").open("w") as log:
            subprocess.run([src/"x128", "-default",
                            *(["-kernal", os.environ["C128_KERNAL"]] if "C128_KERNAL" in os.environ else []),
                            "-pal", "-warp", "+sound",
                            "-directory", "vice/vice/data", "-drive8type", "1581", "-drive8truedrive",
                            "+trapdevice8", ("-" if ram else "+")+"drive8ram2000", "-dos1581",
                            out/rom if patched else Path("rom")/original, "-keybuf", "sys4864\n",
                            "-initbreak", "reset", "-moncommands", folder/"commands", "-monlog",
                            "-monlogname", folder/"monitor.log", "-limitcycles", "90000000"],
                           check=True, timeout=110, stdout=log, stderr=log)
        trace = (folder/"monitor.log").read_bytes()
        assert b"exec b8d5)" in trace and b"exec be06)" in trace and trace.count(b"exec bb11)") == 2
        for tag, status in expected.items():
            result = (folder/("s-"+tag)).read_bytes()
            # On successful LOAD the KERNAL defines carry and X/Y only.
            if status:
                assert result[0] == status, (tag, result)
            if len(result) == 4:
                assert result[3] & 1 == bool(status), (tag, result)
                if tag == "directory":
                    assert b'PC 12' in (folder/tag).read_bytes() and b"DIR" in (folder/tag).read_bytes()
                elif not status:
                    contents = (folder/tag).read_bytes()
                    assert int.from_bytes(result[1:3], "little") == 0x4000 + len(contents), (tag, result)
                    assert contents == data[2:2+len(contents)], tag
        status = (folder/"s-query").read_bytes()[0]
        assert status in (0x20, 0xa0)
        assert (folder/"s-query").read_bytes() == bytes([status, status, 9, 0, 1, 9, 1])
        for side in (0, 1):
            assert (folder/f"s-read{side}").read_bytes() == bytes([status])
            offset = side*9*512
            assert (folder/f"side{side}").read_bytes() == raw[offset:offset+512]
        assert b"exec bc01)" in trace and (folder/"s-write").read_bytes() == bytes([status])
        pattern = bytes(c for x in range(256) for c in (x, x ^ 255))
        assert image.read_bytes() == raw[:-512] + pattern
        assert disk.read_bytes() == cbm.read_bytes()
        if patched:
            assert b"exec aa3c)" in trace
            assert trace.count(b"exec c865)") == 10
        print(folder.name, "C128 LOAD and burst OK", flush=True)
