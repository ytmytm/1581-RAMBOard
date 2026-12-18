# 1581-RAMBOard (First Bank)

An 8 KiB RAM expansion and a directory-cache ROM patch for the Commodore
1581. The hardware fits directly on the drive motherboard without an
adapter PCB. The firmware supports Commodore DOS 318045-02 and JiffyDOS
for the 1581.

With the default directory cache, VICE benchmarks measured **about 20%
less average LOAD time for 512-byte files** and **1–2% less for larger
files** compared with the stock ROM. The measured savings were 19.75%
for shuffled 512-byte files, 1.61% for shuffled 12 KiB files, and 1.09%
for Turrican II's files after startup. Gains depend on file size and
access order. See the [performance report](PERFORMANCE-TEST.md) for the
workloads and full results.

<img src="1581-16k-RAM.jpg" width="640" alt="62256 SRAM installed at U3 in a 1581 replica, wired to the U6 address decoder">

## What you get

Opening a file by name requires searching the directory on track 40 of
an ordinary 1581 disk. After reading file data on other tracks, the stock 1581
must move the head back to track 40, read the directory, and seek to the
next file's data. That data may begin on the same track as the previous
file ended, or on a neighboring track. The trip to the directory adds
head movement and rotational waiting to each new file lookup.

The default patch keeps up to 31 directory-track sectors in the extra
RAM. Once the needed sectors are cached, DOS can find the next file by
name while the head stays near the data. The cache follows the active
directory track, including directories inside native partitions.

I also tested caching both sides of a cylinder. The stock ROM already
buffers one side. Filling both sides on every miss reads extra data and
adds rotational waiting. In the shuffled workloads this variant was
slower than stock. Directory caching saves the repeated trip to the directory
while ordinary data reads and writes continue to use the original one-side
track buffer.

See the [performance report](PERFORMANCE-TEST.md) for measurements and test conditions.

## Hardware

U3 and U6 are shown on the drive schematic.
[Commodore 1581 schematic, sheet 15](https://www.zimmers.net/anonftp/pub/cbm/schematics/drives/new/1581/1581-15.gif)

U3 holds the stock 6264 SRAM at `$0000–$1FFF`. The unused U6 decoder
output for `$2000–$3FFF` selects the extra 8 KiB. Choose one of the
following modifications.

### Replace U3 with a 62256 (pictured)

Parts: one 32 KiB 62256 SRAM, two 1N4148 diodes, a 10 kΩ resistor and wire.
This uses 16 KiB of the chip and keeps the RAM stack low.

1. Remove the original SRAM. Lift pins **1, 20 and 22** of the 62256 clear of the socket and insert its remaining pins at U3.
2. Wire lifted pin **1** to **U6 pin 2** (the drive's A13 address signal).
3. Join lifted pins **20** and **22**. Pull this junction up to **U3 pin 28** (+5 V) through the resistor.
4. Connect both diode **unbanded anodes** to the **20+22** junction. Connect one **banded cathode** to **U6 pin 4** and the other to **U6 pin 5**.

Either active-low decoder output can now enable the SRAM.

### Piggyback a second 6264

Leave the original 6264 at U3. Lift pins **20 and 22** of the second 6264
and solder its remaining pins to their counterparts on the original.
Join the two lifted pins together and wire them to **U6 pin 5**.

## Firmware and assembly

Install Java, GNU Make and [KickAssembler](https://theweb.dk/KickAssembler/).
Place `KickAss.jar` in `tools/`. From the project root:

```sh
make help     # list targets, options and examples
make          # Commodore DOS, directory cache
make jiffy    # JiffyDOS, directory cache
```

The stock build uses the included [318045-02 ROM](rom/1581-rom.318045-02.bin).
For JiffyDOS, supply your own `rom/JiffyDOS_1581.bin`. Program the resulting
32 KiB image into a compatible drive ROM replacement. The default images are
`1581-318045-02-patched.bin` and `JiffyDOS_1581-patched.bin` in `build/directory/`.

### JiffyDOS 1581 ROM and patches

The **unmodified** 32 KiB `rom/JiffyDOS_1581.bin` used for testing reports
`73,(C) 1989 JIFFYDOS 6.0 1581,00,00` on channel 15 after `UI`.
Its SHA-256 is `ed5fd5b75b204c7134b6294584b80cd2b68611393549f68d0b21c5b9d1818525`.

This JiffyDOS image matches the older 318045-01 ROM at all three locations
listed in [AAY1581's ROM comparison](https://www.the-dreams.de/aay81/ROMVER.HTM).
Every JiffyDOS build applies both changes from 318045-02.

- **ROM checksum** — Setting the branch offset at `$AF8C` to zero lets
  startup continue when the modified ROM fails the additive checksum.
- **Controller interrupts** — At `$C160`, the ROM jumps to `$C5AF` and
  executes `SEI` before `JMP ($0048)`. This masks IRQs on entry to each
  controller job. In [VICE tests](doc/JIFFYDOS_ROM_DIFF_BY_FUNCTION.md#controller-dispatch-in-the-patched-jiffydos-rom),
  the original JiffyDOS already had IRQs masked during normal operation.
  We verified the safeguard by clearing the interrupt mask in the monitor.

Both ROM families also bypass the ROM CRC check at `$ABBC` and include
the selected [RAM cache](#cache-options). The [WD1772 seek-speed fix](#wd1772-seek-speed-and-jumper-j1)
and [write precompensation fix](#write-precompensation-on-the-wd1770-and-wd1772)
are enabled by default in both builds.

### Automated builds and releases

GitHub Actions builds the three Commodore DOS cache variants on pushes to
`main`, pull requests and manual runs. The `1581-ramboard-roms` artifact
contains the 32 KiB ROM images and `SHA256SUMS`. Pushing a version tag such
as `v1.0` also creates a GitHub Release with those files attached.

Use `1581-318045-02-patched.bin` for the recommended directory cache.
The `-cylinder-patched.bin` and `-combined-patched.bin` images contain the
optional comparison variants.

To publish version 1.0 after pushing the release commit to GitHub, run
`git tag -a v1.0 -m "1581 RAMBOard v1.0"` followed by
`git push origin v1.0`. The workflow assembles and checks the ROM sizes
and checksums. Emulator test results are recorded in the performance
report.

### Cache options

All three builds use [rampatch.asm](rampatch.asm). **Directory only is the
recommended configuration.** The two full-cylinder variants are available
for comparison.

| Make option | KickAssembler option | Expansion RAM use | Output directory |
|---|---|---|---|
| `CACHE=directory` (default) | none | 31 directory-sector slots | `build/directory/` |
| `CACHE=cylinder` | `-define CYLINDER_ONLY` | second side of the current cylinder | `build/cylinder/` |
| `CACHE=combined` | `-define FULL_CYLINDER` | second side plus 11 directory-sector slots | `build/combined/` |

For example, `make CACHE=cylinder` builds the stock cylinder-only ROM and
`make jiffy CACHE=combined` builds the combined JiffyDOS ROM. The filenames
are the same in each output directory. Direct KickAssembler builds select
the JiffyDOS input with `-define ROM1581_JIFFYDOS`.

### WD1772 seek speed and jumper J1

**Check the controller marking at U4 before fitting the ROM. Close J1 for a
WD1770 and leave it open for a WD1772.** Some boards label it JP1. The ROM
reads the jumper at reset and cannot identify the chip itself.

**Why change the step-rate bits from `01` to `11`?** Commodore's 1581 ROM
has a WD1772 seek-speed bug. With J1 open, the
[original Commodore reset routine](https://github.com/mist64/cbmsrc/blob/master/DOS_1581/mrout.src#L67-L80)
increments five command bytes, changing their two low bits from `00` to
`01`. JiffyDOS does the same. Commodore likely relied on the
[preliminary Western Digital data sheet, page 6](https://hxc2001.com/download/datasheet/floppy/thirdparty/FDC/WesternDigital/WD1772.pdf#page=6),
which listed `01` as 3 ms per step on the WD1772. Western Digital corrected
the table in the [final WD177x data sheet, page 6](https://colorcomputerarchive.com/coco/Documents/Manuals/Hardware/Western%20Digital%20Floppy%20Controller%20-%20WD177X.pdf#page=6).
The ROM's `01` setting actually takes 12 ms per step, four times the
intended 3 ms. The patch selects `11` to get 3 ms.

The [Atari Wiki discussion of WD1772 step rates](https://atari-wiki.co.uk/index.php?title=WD1772_Floppy_Disk_Controller)
explains the error in the preliminary table. On the WD1772, `01` takes
12 ms per step and `11` takes 3 ms. The [VICE controller timing table](https://github.com/VICE-Team/svn-mirror/blob/d42af9f885458934499c3c81957e5265e7d4d7bb/vice/src/drive/iec/wd1770.c#L54-L57)
uses the same values and shows why J1 matters. On the WD1770, `11` takes
30 ms. The default patch therefore selects `11` only with J1 open and
keeps `00` (6 ms) with J1 closed. This applies to RESTORE, SEEK, STEP,
STEP IN and STEP OUT in all cache builds.

| Controller | J1 closed | J1 open |
|---|---|---|
| WD1770 | **Correct, 6 ms** | Very slow, 30 ms (5× longer per step) |
| WD1772 | Slower, 6 ms (2× longer per step) | **Correct, 3 ms** |

Compare long seeks between the same two tracks with the default patch.
Opening J1 makes a WD1772 faster and a WD1770 much slower.

To keep the original rates, use `make WD1772_FAST=0` or
`make jiffy WD1772_FAST=0`. These images go into `build/<cache>/stock-step/`.
For direct KickAssembler builds use `-define STOCK_STEP_RATE`.

### Write precompensation on the WD1770 and WD1772

The [WD177x command table, page 6](https://colorcomputerarchive.com/coco/Documents/Manuals/Hardware/Western%20Digital%20Floppy%20Controller%20-%20WD177X.pdf#page=6)
defines bit 1 of WRITE SECTOR and WRITE TRACK as active low. Clearing it
enables precompensation. The [Commodore source](https://github.com/mist64/cbmsrc/blob/master/DOS_1581/equate.src#L138)
specifies a threshold of 43, but the [original routine](https://github.com/mist64/cbmsrc/blob/master/DOS_1581/msub.src#L629-L647)
sets the bit at or above the threshold and subtracts the first **sector** ID
from the track ID. On a standard disk that subtraction wraps at cylinder 0.

The default patch subtracts the first physical track ID (`$8E`) instead.
It disables precompensation on cylinders 0–42 and enables it on cylinders
43–79 (DOS tracks 44–80). Formatting and cache writes use this rule.
Direct physical writes (`SP_WRITE`, job `$A6`) also recalculate the bit
instead of reusing the previous command's setting.

Precompensation shifts individual write pulses to compensate for magnetic
effects that can shift the peaks detected during readback. It leaves the
nominal data rate unchanged. VICE tests check the commands sent to the
controller. The effect on physical disk reliability remains unmeasured.

Use `make PRECOMP_FIX=0` or `make jiffy PRECOMP_FIX=0` to keep the original
behavior independently of `WD1772_FAST`. This adds `stock-precomp/` to the
output path. Direct KickAssembler builds use `-define STOCK_PRECOMP`.

## How the directory cache works

Each slot holds one 256-byte logical sector. The default build uses pages
`$20–$3E` for sectors 0–30; the combined build uses pages `$34–$3E` for
sectors 0–10. Track tags start at `$3F00`. The ROM uses the current
directory track in `$022B`, including inside a partition.

A successful logical read fills the slot on demand. A hit copies the sector
into the DOS job buffer. A logical write invalidates its sector-number slot
across tracks. Special controller jobs that can change disk contents or
geometry invalidate all slots. Media-change handling also discards old data before DOS can
reuse the previous disk header. The [full-cylinder implementation notes](doc/TECHNICAL.md)
describe the optional two-sided track buffer.

## Testing in VICE

Build VICE with the supplied [1581 RAM and controller patch](vice-1581-ram-expansion.patch).
With the GTK3 VICE build dependencies installed:

```sh
git clone https://github.com/VICE-Team/svn-mirror.git vice
git -C vice checkout 157e7449f59c871687838986c3979f5abccd2b68
git -C vice apply ../vice-1581-ram-expansion.patch
make vice-build
```

Use `make run DISK=mydisk.d81` or `make run-jiffy DISK=mydisk.d81`
with a disposable disk image. The default is the local `tests/fixtures/test.d81`. Both targets select a true 1581 at device 8 and enable
`-drive8ram2000`. Rebuild VICE if you previously applied the RAM-only patch.
Use a clean checkout for the commands above.

The patched emulator defaults to a WD1770. At drive reset, automatic J1
selection closes the jumper for a WD1770 and opens it for a WD1772.
Use `WD177X` and `J1` with `make run`, `make run-jiffy` or `make test`.
These select the emulated hardware. `WD1772_FAST` controls the ROM code.

| Example | Equivalent VICE options | Patched step time |
|---|---|---|
| `make test WD177X=1770` | `-drive8wd177x 1770 -drive8j1 -1` | 6 ms |
| `make test WD177X=1772` | `-drive8wd177x 1772 -drive8j1 -1` | 3 ms |
| `make test WD177X=1770 J1=0` | `-drive8wd177x 1770 -drive8j1 0` (open) | 30 ms |
| `make test WD177X=1772 J1=1` | `-drive8wd177x 1772 -drive8j1 1` (closed) | 6 ms |

Run `tests/step-rate.sh` to check the reset commands and time a 29-cylinder
seek for both controllers, both jumper positions and automatic selection.
`make test` checks reads, writes, disk swaps and cache coherence in VICE
x64sc for Commodore DOS and all three cache variants. If
`rom/JiffyDOS_1581.bin` exists, it repeats those tests with JiffyDOS and
runs the JiffyDOS interrupt check. Without that file the suite finishes
after the Commodore DOS tests.

An unpatched drive can return the old disk title or, with JiffyDOS, the
entire previous directory immediately after a swap. The test reports
these known results as `XFAIL`. Every patched ROM must return the new
directory byte for byte.

See the [performance report](PERFORMANCE-TEST.md#reproducing-the-measurements)
for the older emulator settings used in the published measurements.

For native CBM partition checks, run
`python3 tests/partitions.py`, or `python3 tests/partitions.py --jiffy`
to include your private JiffyDOS ROM. These tests generate their own disposable images and payloads, as does
`python3 tests/random-read.py`. They require the patched VICE build,
KickAssembler, Python 3 and Java.
The [benchmark instructions](PERFORMANCE-TEST.md#reproducing-the-measurements)
also cover random access and the optional Turrican II image.

For the Turrican II benchmark, supply your own D81 using `--game-image`.
The 64'er benchmark additionally requires a local copy of
`speed-test-fixed.prg` and a disposable blank D81. Local benchmark inputs
can be kept in the Git-ignored `tests/fixtures/` directory.

The [Floppy-Speed-Test results](PERFORMANCE-TEST.md#64er-floppy-speed-test) compare all four cache configurations with Commodore and JiffyDOS ROMs.

## Related projects and references

- [1541-RAMBOard](https://github.com/ytmytm/1541-RAMBOardII)
- [1551-RAMBOard (First Bank)](https://github.com/ytmytm/1551-RAMBOard)
- [1571 Track Cache ROM](https://github.com/ytmytm/1571-TrackCacheROM)
- [All About Your 1581](https://www.the-dreams.de/aay81/INDEX.HTM), annotated ROM disassembly
