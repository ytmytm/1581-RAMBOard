# 1581-RAMBOard (First Bank)

An 8 KiB RAM expansion and a directory-cache ROM patch for the Commodore
1581. The hardware fits directly on the drive motherboard without an
adapter PCB. The firmware supports Commodore DOS 318045-02 and JiffyDOS
for the 1581.

<img src="1581-16k-RAM.jpg" width="640" alt="62256 SRAM installed at U3 in a 1581 replica, wired to the U6 address decoder">

## What you get

Opening a file by name requires searching the directory on track 40 of
an ordinary D81. After reading file data on other tracks, the stock 1581
must move the head back to track 40, read the directory, and seek to the
next file's data. That data may begin on the same track as the previous
file ended, or on a neighboring track. The trip to the directory adds
head movement and rotational waiting to each new file lookup.

The default patch keeps up to 31 directory-track sectors in the extra
RAM. Once the needed sectors are cached, DOS can find the next file by
name while the head stays near the data. The cache follows the active
directory track, including directories inside native partitions.

We also tested caching both sides of a cylinder. The stock ROM already
buffers one side. Filling both sides on every miss reads extra data and
adds rotational waiting. In our shuffled workloads this variant was
slower than stock, including Turrican II after startup. Directory caching
saves the repeated trip to the directory while ordinary data reads and
writes continue to use the original one-side track buffer.

In VICE, returning to a small directory after loading a file took 59% less
time than with stock firmware. Shuffled reads of 512-byte files took 19.75%
less time; for 12 KiB files the saving was 1.61%. On the Turrican II disk,
loading the 14 remaining files after startup took 1.09% less time. The
first directory listing on the small test disk took 2.71% longer. See the
[performance report](PERFORMANCE-TEST.md) for measurements and test conditions.

## Hardware

U3 holds the stock 6264 SRAM at `$0000–$1FFF`. The unused U6 decoder
output for `$2000–$3FFF` selects the extra 8 KiB. Choose one of the
following modifications. The photograph above shows the single-chip version.
[Original build notes and photograph by ytm, Plus/4 World, post 15](https://plus4world.com/forum/54648#post15).

### Replace U3 with a 62256 (pictured)

Parts: one 32 KiB 62256 SRAM, two 1N4148 diodes, a 10 kΩ resistor and wire.
This uses 16 KiB of the chip and keeps the RAM stack low.

1. Remove the original SRAM. Lift pins **1, 20 and 22** of the 62256 clear of the socket and insert its remaining pins at U3.
2. Wire lifted pin **1** to **U6 pin 2** (the drive's A13 address signal).
3. Join lifted pins **20** and **22**. Pull this junction up to **U3 pin 28** (+5 V) through the resistor.
4. Connect both diode **anodes** to the junction. Connect one **banded cathode** to **U6 pin 4** and the other to **U6 pin 5**.

Either active-low decoder output can now enable the SRAM.

### Piggyback a second 6264

Leave the original 6264 at U3. Lift pins **20 and 22** of the second 6264
and solder its remaining pins to their counterparts on the original.
Join the two lifted pins together and wire them to **U6 pin 5**.
Check clearance under the mechanism bracket: the two chips stacked on a
socket were too tall in the author's 1581 replica.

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

### Automated builds and releases

GitHub Actions builds the three Commodore DOS cache variants on pushes to
`main`, pull requests and manual runs. The `1581-ramboard-roms` artifact
contains the 32 KiB ROM images and `SHA256SUMS`. Pushing a version tag such
as `v1.0` also creates a GitHub Release with those files attached.

Use `1581-318045-02-patched.bin` for the recommended directory cache.
The `-cylinder-patched.bin` and `-combined-patched.bin` images contain the
optional comparison variants. JiffyDOS builds require your own ROM and
are available locally through `make jiffy`.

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

Build VICE with the supplied [1581 RAM expansion patch](vice-1581-ram-expansion.patch).
With the GTK3 VICE build dependencies installed:

```sh
git clone https://github.com/VICE-Team/svn-mirror.git vice
git -C vice checkout 157e7449f59c871687838986c3979f5abccd2b68
git -C vice apply ../vice-1581-ram-expansion.patch
make vice-build
```

Use `make run DISK=mydisk.d81` or `make run-jiffy DISK=mydisk.d81`
with a disposable disk image. The default is the local `tests/fixtures/test.d81`. Both targets select a true 1581 at device 8 and enable
`-drive8ram2000`. For the automated read, write and disk-swap checks run
`make test`. For native CBM partition checks, run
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
- [1551-RAMBOard (First Bank)](https://github.com/ytmytm/1551-RAMBOard-FirstBank)
- [1571 Track Cache ROM](https://github.com/ytmytm/1571-TrackCacheROM)
- [All About Your 1581](https://www.the-dreams.de/aay81/INDEX.HTM), annotated ROM disassembly
- [Commodore 1581 schematic, sheet 15](https://www.zimmers.net/anonftp/pub/cbm/schematics/drives/new/1581/1581-15.gif)
