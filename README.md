# 1581-RAMBOard (First Bank)

The default ROM patch uses 8 KiB of expansion RAM to retain directory-track
sectors between file accesses. The 1581 continues to read and write ordinary
files through its original one-side track buffer. An optional build combines
directory caching with the experimental two-side cylinder cache.

Build the patched ROM locally from stock 318045-02 firmware or your own JiffyDOS image.

<img src="1581-16k-RAM.jpg" width=640 alt="1581 with 16K RAM expansion">

## Background

The 1581 is the only Commodore drive that has a built-in track cache: 5120 bytes at `$0C00-$1FFF`, enough for one side of a cylinder (10 physical sectors of 512 bytes = 20 logical sectors of 256 bytes).

Each logical track holds 40 sectors of 256 bytes. Loading a file can evict
the directory from the stock track buffer. Retaining the directory lets the
next file lookup run without returning the head to the directory track.

## Hardware

A stock 1581 has 8K of SRAM (6264) at `$0000-$1FFF`. The address decoder U6 (74LS139) already generates a select signal `/Y1` for `$2000-$3FFF` -- it is just not connected to anything.

First option: remove the original 8K RAM from the U3 socket, use a 32K 62256 with pins 1, 20, and 22 bent up (so they do not go into the socket), then:

1. Connect pin 1 of the 62256 to U6 pin 2 (address line A13).
2. Build a diode AND gate: pull-up resistor (e.g. 10K) from VCC (e.g. pin 28 of the new RAM) to the junction of pins 20 and 22; both diode anodes to that junction; first diode cathode to U6 pin 4 (`/Y0`), second cathode to U6 pin 5 (`/Y1`). Tie pins 20 and 22 of the 62256 together so `/CE` and `/OE` are driven by the same signal.

```
             VCC (U3-28)
              |
            R10K
              |
U6-4 ---|<----+-----+- U3-20 (/CE)
U6-5 ---|<----/     \- U3-22 (/OE)

U6-2 ----------------- U3-1  (A13)
```

The diode circuit combines `/Y0` and `/Y1` so the 62256 responds to both `$0000-$1FFF` and `$2000-$3FFF`.

**Simplest option (piggy-back):** Use a second 6264 (8K RAM), bend pins 20 and 22 up, piggy-back all other pins onto the existing RAM U3, and connect pins 20 and 22 of the new chip to each other and to U6 pin 5 (`/Y1`). No diodes or resistor. Note: with U3 in a socket the stack may be too tall to clear the drive mechanism in some 1581 units; it may fit in an original 1581 or if U3 is soldered in.

## Configuration and assembly

You need [KickAssembler](http://www.theweb.dk/KickAssembler/Main.html#frontpage) to assemble this code.

There is only one source file: [rampatch.asm](rampatch.asm). It reads a ROM image as input, applies patches, and saves the result.

The repository includes the stock ROM at `rom/1581-rom.318045-02.bin` (the Makefile can download it if missing). JiffyDOS ROM is not included -- provide your own.

On the top of [rampatch.asm](rampatch.asm) there are configuration options -- uncomment exactly one:

- `ROM1581_318045_02` -- stock 1581 ROM (default)
- `ROM1581_JIFFYDOS` -- JiffyDOS 1581 ROM

### Build (Linux/WSL)

**Requirements**: `make`, Java, [KickAssembler](http://www.theweb.dk/KickAssembler/Main.html#frontpage) at `tools/KickAss.jar`

```sh
make              # build patched stock ROM (1581-318045-02-patched.bin)
make jiffy        # build patched JiffyDOS ROM (JiffyDOS_1581-patched.bin)
```

Flash the resulting 32K binary onto an EEPROM and try it out.

## Testing in VICE

This repo includes `vice-1581-ram-expansion.patch` which adds `$2000-$3FFF` RAM expansion to VICE's 1581 emulation, activated by the `-drive8ram2000` command-line flag.

```sh
git clone https://github.com/VICE-Team/svn-mirror.git vice
git -C vice checkout 157e7449f59c871687838986c3979f5abccd2b68
git -C vice apply ../vice-1581-ram-expansion.patch
make vice-build   # build VICE after applying the patch
# Place your own test.d81 in the project directory before running.
make run          # run VICE with patched stock ROM + RAM expansion
make run-jiffy    # run VICE with patched JiffyDOS ROM + RAM expansion
```

## Directory cache

The default build uses pages `$20-$3E` for logical sectors 0–30 of the active
directory track. The combined build reserves pages `$20-$33` for the second
side and uses `$34-$3E` for sectors 0–10. Each slot in either build has a
track tag at `$3F00 + sector`. DOS supplies the directory track in `$022B`,
including for partitions. Sectors outside these ranges follow the normal
controller path. Build the combined ROM in a separate output directory with
`java -jar tools/KickAss.jar rampatch.asm -define FULL_CYLINDER -odir /tmp/combined`
after creating the directory.

The controller checks tags for ordinary logical READ jobs. It fills a slot
when the ROM copies a successful read into the caller's buffer at `$CF84`.
A hit copies the sector into the requested buffer and finishes through the
ROM's normal job-completion routine. Writes, reset and special jobs discard
the tags. Disk-change handling covers the periodic controller poll, head
stepping that acknowledges the change, and DOS auto-initialization before
OPEN. This last check prevents the old header from being returned when
two images with the same ID are exchanged between consecutive calls.

## VICE measurements

See [PERFORMANCE-TEST.md](PERFORMANCE-TEST.md) for the consolidated results, per-file timings and reproduction commands.

Run `tests/read-bench.sh` with the local VICE build. The benchmark uses the
C64 KERNAL on PAL, true 1581 emulation, expansion enabled for every ROM,
and private D81 copies. The first three operations run in sequence on an
image containing one 16 KiB file. The last times a second LOAD of the
last one-byte file in a directory with 160 entries. Times include IEC
transfer, in emulated C64 cycles.

| LOAD operation | Stock 318045-02 | Directory only (31 slots) | Both sides + directory (11 slots) |
|---|---:|---:|---:|
| First directory | 993,987 | 1,021,268 | 1,217,992 |
| 16 KiB PRG | 31,800,795 | 31,793,674 | 32,537,002 |
| Directory after PRG | 535,884 | 220,478 | 220,436 |
| Repeated LOAD of file 160 | 1,090,650 | 227,443 | 1,250,604 |

Directory-only reduced time by 59% for the return to the small directory
and 79% for the repeated lookup in the larger one. Its first directory
load cost 2.7% more. The combined cache helped the small directory but was
15% slower than stock on the large-directory workload.

The regression checks compare the entire 16 KiB payload, directory listings,
SAVE/readback and SCRATCH. They swap disks with identical IDs, create and
format a partition, return to the root, initialize and reset the drive,
and exercise missing-file and no-disk errors. Measurements apply to VICE.

### Random file reads and disk swaps

Run `python3 tests/random-read.py` from the repository root. The benchmark
selects one file from each of 20 directory sectors, including entries 20
and 40, and shuffles their LOAD order with seed 1581. Each timed file has
12 KiB of payload. Short filler files bring the directory to 160 entries.
Before starting VICE the test follows the on-disk directory and file links
on both images, verifies the payloads and checks that every measured file
occupies 49 blocks, spans at least two cylinders and uses both sides.
The measured entries cover T40/S3–S22. On image A, entry 20 (`F019`) is at T40/S5 and entry 40 (`F039`) at T40/S7.

| ROM | Cycles for 20 × 12 KiB LOADs | Time vs. stock |
|---|---:|---:|
| Stock 318045-02 | 493,658,953 | baseline |
| Both sides only | 518,914,703 | +5.12% |
| Directory only | 485,684,256 | -1.62% |
| Both sides + directory | 515,188,427 | +4.36% |

The earlier short-file workload used 32 random LOADs from 160 distinct
512-byte files. Their entries occupied 16 directory sectors and each file
used three blocks. Its results, in emulated C64 cycles, were:

| ROM | Cycles for 32 LOADs | Time vs. stock |
|---|---:|---:|
| Stock 318045-02 | 59,494,138 | baseline |
| Both sides only (source at `9707692`) | 71,011,333 | +19.4% |
| Directory only | 47,744,816 | −19.7% |
| Both sides + directory | 63,670,030 | +7.0% |

After the timed reads, the benchmark performs four immediate disk swaps (A→B→A→B→A).
Both images have ID 81 and matching filenames and sizes. File contents
differ between images, and half the names are exchanged in adjacent pairs.
The first LOAD after each swap repeats the last filename from the previous
disk. The test verifies the full 12 KiB after each LOAD, including the ten extra
LOADs used to warm and probe the caches across the swaps.

### Random reads on the Turrican II disk

`python3 tests/random-read.py --game-image Turrican_2_1992_Rainbow_Arts.d81`
reads all 16 PRGs in the same shuffled order (seed 1581) on each of the
four ROMs. VICE starts fresh for each ROM and keeps the drive running
between LOADs. The original directory occupies T40/S3–S5. Payloads range
from 250 to 36,905 bytes and total 271,470 bytes, excluding the two-byte
PRG load addresses. Each KERNAL LOAD goes to C64 RAM at $0800 for full
byte comparison against the file chain on a private copy of the image.
This measures ordinary IEC file loading, without running the game's loader.

| ROM | Cycles for all 16 LOADs | Time vs. stock |
|---|---:|---:|
| Stock 318045-02 | 535,949,540 | baseline |
| Both sides only | 561,706,616 | +4.81% |
| Directory only | 530,671,288 | -0.98% |
| Both sides + directory | 552,986,083 | +3.18% |

Image SHA-256: `2a97c071c1f71a76e44e7443bab6111c22c96d0840eb02139103521247d005d1`.
The script prints the shuffled filename, directory track/sector, payload
size and emulated cycle count for every LOAD.

### Historical full-cylinder measurements

#### https://www.c64-wiki.com/wiki/Comparison_of_fast_loaders

![VICE: stock 1581](vice-1581-stock.png)
*Stock 1581 ROM, no RAM expansion*

![VICE: 1581 with RAM expansion](vice-1581-ram.png)
*Patched stock 1581 ROM with `-drive8ram2000`*

![VICE: patched JiffyDOS 1581 + RAM, C64 stock](vice-1581-jiffy-ram-c64-stock.png)
*Patched JiffyDOS 1581 + RAM, C64 stock Kernal*

![VICE: patched JiffyDOS 1581 + RAM, C64 Jiffy](vice-1581-jiffy-ram-c64-jiffy.png)
*Patched JiffyDOS 1581 + RAM, C64 JiffyDOS*

### Full-cylinder trade-offs

- First access to a track is ~200 ms slower (reading 2 sides instead of 1)
- If a file uses only one side, the extra read is wasted
- Cache writes to disk take longer (2 sides to write back)

## Optional full-cylinder implementation

The original full-cylinder patch modifies 38 bytes of existing ROM code and adds 154 bytes of new code in a free area at `$C865-$C8FE` (filled with `$FF` in both stock and JiffyDOS ROMs).

### Cache layout

```
$0C00-$1FFF  Side 0 cache  (5120 B, 10 physical sectors) -- existing
$2000-$33FF  Side 1 cache  (5120 B, 10 physical sectors) -- new RAM
```

### Key changes

1. **JTRANS_TS** (`$CEDC`): the logical-to-physical translation now computes a cache offset of 0-39 (full cylinder) instead of 0-19 (one side). Side 1 sectors get offset +20, placing them at `$2000-$33FF`.

2. **Cache-hit check** (`$CF51`): the side comparison (`$96` vs `$97`) is removed. If the track matches, both sides are in cache.

3. **Read routine** (`$C900`): after reading side 0, the patch re-enters C900 with the cache base shifted to `$2000` and side set to 1, reading side 1 into `$2000-$33FF`. The `$8C` register (cache base) is restored after both sides are read.

4. **Write routine** (`$C600`): same double-pass approach. Side 0 is written first, then side 1.

5. **Verify** (`$CA00`): both sides are verified sequentially after a write.

6. **Job dispatch table**: READ_DV, WRITE_DV, TREAD_DV, TWRT_DV are routed through a wrapper that forces side 0 before entering the read/write loop. Physical track jobs (TPREAD_DV, TPWRT_DV) bypass the wrapper.

7. **ROM checksums disabled**: both the CRC-16 check at `$ABBC` and the additive checksum at `$AF8B` are patched out so the modified ROM boots without lockup. The additive checksum patch is necessary only for JiffyDOS (stock ROM already has it disabled) but is applied unconditionally as a no-op on stock.

8. **Side marker protection**: `STA $97` in SIDE_DV (`$C571`) and BUFMOVE_DV (`$C59E`) is NOPed out to prevent overwriting the "both sides cached" marker (`$97 = $FF`).

For the full annotated specification of every patched byte, see [doc/TECHNICAL.md](doc/TECHNICAL.md).

## JiffyDOS compatibility

JiffyDOS modifies the IEC bus protocol, ATN handling, and fast serial routines -- all in ROM regions that do not overlap with our cache patches. The free area at `$C865-$C8FF` is identical in both ROMs.

The only JiffyDOS-specific issue was the additive ROM checksum at `$AF8B`: JiffyDOS re-enables this check (the stock ROM has it disabled), and our patches change the ROM sum, causing a boot lockup. The fix disables this check. See [doc/JIFFYDOS_ROM_DIFF_BY_FUNCTION.md](doc/JIFFYDOS_ROM_DIFF_BY_FUNCTION.md) for a full comparison.

## Related projects

- [**1541-RAMBOard**](https://github.com/ytmytm/1541-RAMBOardII) -- track cache for 1541
- [**1551-RAMBOard**](https://github.com/ytmytm/1551-RAMBOard-FirstBank) -- track cache for 1551
- [**1571 Track Cache ROM**](https://github.com/ytmytm/1571-TrackCacheROM) -- track cache for 1571

## References

- [All About Your 1581](https://www.the-dreams.de/aay81/INDEX.HTM) (AAY1581 v0.13) by Ninja/The Dreams -- ROM disassembly with comments by Peter Steiner
- [1581 schematic, sheet 15](https://www.zimmers.net/anonftp/pub/cbm/schematics/drives/new/1581/1581-15.gif) -- address decoder detail
