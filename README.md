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

### Optional PC floppy mode

See the [FAT12 User Manual](FAT12-USER-MANUAL.md) for a quick start, BASIC examples and troubleshooting.

[config.mk](config.mk) selects the patches at assembly time. Existing builds
keep FAT12 disabled. Set `PATCHES=0` to produce an exact copy of the input
ROM in `build/unmodified/`. Command-line settings override the file.

| Build | Target | Output directory with default timing options |
|---|---|---|
| `make FAT12=1 RAMBOARD=0` | Original 8 KiB drive | `build/stock-ram/fat12/` |
| `make FAT12=1 RAMBOARD=1` | 16 KiB drive | `build/directory/fat12/` |

Both builds produce a 32 KiB ROM. Use `make jiffy` with the same options
for a local JiffyDOS image. There is no RAM detection. The 16 KiB version
requires `CACHE=directory`. The two-sided controller patches assume the
Commodore layout and are excluded from PC builds.

The drive starts in CBM DOS. Close data files and insert the target disk
before switching modes. Both commands automatically initialize the disk
in the selected mode.
For a first test, use a copy of a standard PC DD 720 KiB FAT12 disk.

```basic
OPEN15,8,15,"U0>M2":CLOSE15
LOAD"$",8
LIST
OPEN15,8,15,"CD:GAMES":CLOSE15
LOAD"DEMO.PRG",8,1
```

| Command | Operation |
|---|---|
| `U0>M2` or `I` while in PC mode | Mount the disk at its root and check both FATs |
| `CD:NAME` or `CD/NAME` | Enter a subdirectory by its displayed name or DOS alias |
| `CD:..`, `CD←` or `CD:←` | Go to the parent (left-arrow character $5F) |
| `CD:/` or `CD/` | Return to the root |
| `MD:NAME` | Create a subdirectory |
| `RD:NAME` | Remove an empty subdirectory. A nonempty one returns error 71 |
| `V` or `V0` | Check the entire directory tree and reclaim orphan clusters in both FAT copies |
| `N0:LABEL` | Quick format a PC disk with a supported 720 KiB BPB, even if the FATs are damaged |
| `N0:LABEL,ID` | Format and verify all tracks, then create FAT12. ID is two characters |
| `R:NEW.PRG=OLD.PRG` | Rename a file within the current directory |
| `S:OLD.PRG` | Delete one file |
| `U0>M0` | Restore CBM DOS, invalidate both caches and run native I |

#### Files and sequential channels

Use regular PRGs with the two-byte little-endian load address in the file.
LOAD and sequential OPEN support `?` and a trailing `*` on 8.3 names. SAVE creates a
file on secondary address 1. Use `SAVE"@0:DEMO.PRG",8` to replace it.
The drive keeps the old chain until the new directory entry is on disk,
so replacement needs enough free clusters for the entire new file.
A file already open for reading cannot be replaced (error 70).

```basic
10 OPEN2,8,2,"@0:DATA.SEQ,S,W"
20 PRINT#2,"ALPHA,42":CLOSE2
30 OPEN2,8,2,"DATA.SEQ,S,A"
40 PRINT#2,"BETA,17":CLOSE2
50 OPEN2,8,2,"DATA.SEQ,S,R"
60 INPUT#2,A$,N:PRINT A$,N
70 GET#2,B$:PRINT B$;:IF ST=0 THEN 70
80 CLOSE2
```

The [ROM](fat12.asm) supports three concurrent readers, one writer and the
status channel. Close data files before listing a directory or changing
directories. The filename includes any extension. For example,
`OPEN2,8,2,"DATA.PRG,S,R"`, `OPEN2,8,2,"DATA.PRG,U,R"` and
`OPEN2,8,2,"DATA.PRG,R"` read the same bytes. The optional S/P/U type
never adds, removes or checks an extension. The listing shows PRG for
`.PRG`, USR for `.USR` and SEQ for other files as display hints only.

Data passes through unchanged, including PETSCII and carriage returns.
Use R for reading. W creates a file and returns 63 if it already exists.
Only `@0:NAME,W` replaces an existing file. A opens an existing writable
file at EOF without truncation. M starts the same update channel at byte
zero. Both modes allow interleaved reads and writes, and share the single
writer slot with W. On sd2iec, M for ordinary FAT files is read-only.
Opening with W and closing immediately creates a zero-byte file. IEC
attaches EOI to a byte, so the drive sends one NUL with EOI for an empty
stream. On C64 BASIC,
`GET#` returns an empty string and `ST=64`. A binary client cannot distinguish
that response from a one-byte file containing NUL.

#### VFAT and the 16-character directory

Both RAM sizes support up to 16 characters per component, including the
extension. Use SHIFT+C= to select the mixed-case C64 character set. The ROM
leaves this choice to the user. In that set PETSCII $41–$5A means a–z and
$C1–$DA means A–Z. In the default graphics set, upper-case PC letters can
appear as graphics. Filename lookup ignores ASCII case. The drive converts
names between PETSCII and ASCII while leaving file contents unchanged.

The reverse-video heading shows the volume label at the root (or `PC FAT12`
if absent) and the current directory name below it. The listing omits
`.` and keeps `..`. Each block is one FAT allocation unit, **1024 bytes**
(two 512-byte sectors). The file count rounds up to whole clusters. Empty
files and directories show zero. BLOCKS FREE counts unused clusters, so
the clusters used by subdirectories do reduce free space.

The drive stores 8.3 names with independent lower-case flags for the base
and extension, for example `plain.TXT`. A component with mixed case such
as `MixEd.Bin`, spaces or a longer name gets one or two VFAT slots and a
checked DOS alias such as `MIXED~01.BIN`. The alias counter runs from 01
through 99. A new VFAT file appears empty at OPEN. CLOSE commits data and
size. Rename involving VFAT needs space for a new group of entries. Scratch
and RD remove associated VFAT slots. An invalid sequence or checksum
protects the associated short entry against changes. The root has 112
slots including the volume label. Subdirectories grow by one cluster.

For names longer than 16 characters, the drive shows the first 14 characters
and a two-character suffix. For example, `ABCDEFGHIJKLMNOP-one.txt` and
`ABCDEFGHIJKLMNOP-two.txt` can appear as `ABCDEFGHIJKLMN#1` and
`ABCDEFGHIJKLMN#2`. The first 35 shortened names in directory order share
a counter from `#1` through `#9`, then `#A` through `#Z`. Further entries
use 13 characters and a suffix from `#10` to `#ZZ` in base 36. Beyond
1,295 shortened names, the drive displays the DOS alias.
The counter restarts in each directory. **List again after directory
changes** because adding, deleting or renaming an entry can renumber a
shortcut. The DOS 8.3 alias also works for exact lookup.

Positions 14 and 15 in a new 16-character name reserve `#` for these
suffixes. Unsupported characters in PC names are represented by underscores
and trigger shortening. Reading and updating data preserve the original
long name on disk. Wildcards match DOS aliases.

#### Byte positioning and updates

In PC mode, send `P` ($50) on channel 15, followed by the secondary
address (0–14 or $60–$6E) and one to four bytes of absolute offset,
least significant byte first. Missing high bytes are zero. Use a final
semicolon to suppress CR. Three- and four-byte offsets also accept a
trailing CR. A final fourth byte of $0D is treated as the legacy CR.
The first byte is at offset 0. For a PRG,
offsets 0 and 1 address the two load-address bytes.

```basic
10 OPEN15,8,15,"U0>M2"
20 OPEN7,8,2,"DATA.PRG,S,R"
30 PRINT#15,"P"CHR$(2)CHR$(0)CHR$(4);
40 INPUT#15,E,M$,T,S
50 IF E=0 THEN GET#7,A$:PRINT ASC(A$+CHR$(0))
60 CLOSE7:CLOSE15
```

This positions secondary address 2 (logical file 7) at offset 1024.
The next read returns that byte. Seeking works after EOI. R requires a
position strictly below EOF. A and M allow EOF too. Positions outside those
bounds return 50 and leave the cursor unchanged. A closed channel returns
70. W and directory channels return 64. Native CBM DOS retains its REL
semantics. PC mode does not implement REL records.

For a file of at least four bytes, the following program reads byte 0,
overwrites bytes 1 and 2, then reads back byte 1 on the same channel.

```basic
10 OPEN15,8,15,"U0>M2":OPEN2,8,2,"DATA.BIN,S,A"
20 P$="P"+CHR$(2):Z$=CHR$(0)
30 PRINT#15,P$+Z$+Z$+Z$:GET#2,A$
40 PRINT#15,P$+CHR$(1)+Z$+Z$:PRINT#2,"XY";
50 PRINT#15,P$+CHR$(1)+Z$+Z$:GET#2,B$:PRINT B$
60 CLOSE2:CLOSE15
```

GET#, INPUT# and PRINT# share a byte cursor. The trailing semicolon prevents
PRINT# from writing a carriage return. Writes replace bytes in place and
extend the file once they reach EOF. Seek to the current size or reopen
with A to append. Check the status channel before writing after a seek,
especially if the file size is unknown. A dirty sector is written on a
sector change, successful seek or CLOSE. In-place changes can therefore
reach disk before CLOSE. Always close the file to commit growth.

The drive walks the validated cluster chain from its start using the
in-memory FAT and requests only the target sector from the controller.
It does not stream skipped file data across IEC.

#### FAT timestamps

The drive has no real-time clock. In PC mode, the ROM uses the fixed
local time **2026-12-19 12:00:00** for new files, directories and volume
labels. Writes to existing files preserve the original creation timestamp
and set the modification time and access date at CLOSE, even for an
overwrite that keeps the file size. Reading (including through A or M) and
renaming preserve existing timestamps. FAT stores only a date for access.
The constants `fixedDate` and `fixedTime` are in [fat12.asm](fat12.asm).

#### Validation

Close all streams before issuing `V`. It remounts the disk, compares both
FAT copies and marks reachable clusters in a 90-byte bitmap at $1F00 in
the idle writer buffer. To avoid recursion it follows checked parent
links and rescans the parent directory after each descent. Cross-links,
invalid live chains and invalid dot entries abort the scan with error 71
before any write. Unequal FAT copies prevent mounting with error 74.

Only after a successful scan does the drive free unreachable allocations,
including orphan cycles, preserving $FF0–$FF7 markers. It writes both
FAT copies if anything changed. It leaves directory entries and data
sectors untouched. Back up the disk before validation. Recover any lost
files on a PC first.

#### Formatting and write safety

**Both N commands erase files. Use a disposable disk.** Quick format
checks the boot sector against the supported 720 KiB FAT12 BPB.
It ignores the old FAT copies and directory. It rewrites the boot
sector, both FATs and the root directory, leaving sector formatting and
the data area untouched. Use full format for blank or CBM disks. A full format
also issues the 1581 FORMATDK job with nine sectors per side and PC head
IDs. Use a label of 1–11 upper-case letters or digits. A readable boot
sector with an incompatible BPB returns 75 (FORMAT ERROR). A controller
read failure can return 20 first. PC mode stays selected so the explicit command
`OPEN15,8,15,"N0:PCDISK,81":CLOSE15` can format it. For VICE, start with
a 737280-byte IMG. D81 images use a different geometry.

Writes are **experimental** and are not atomic. Close files before changing
disks. A failed transfer can require repair on the PC. A mismatched FAT
mirror prevents mounting.

The supported BPB specifies 512-byte sectors, 9 sectors per side, 80
cylinders, two heads, 2 sectors per cluster, one reserved sector, two
3-sector FATs, 112 root entries and media byte $F9. In PC mode the controller
uses $0C00–$1DFF for nine sectors. The writer stages a sector at
$1E00–$1FFF. Readers share $0300–$04FF. The drive uses
$0500–$05FF for state and $0600–$0BFF for the entire FAT. The 16 KiB build
adds a 14-slot directory sector cache. Both versions use the physical
controller jobs $B2 and $B4, then $A2 for writeback. VFAT keeps a
16-character window in $0530–$053F. Directory changes reuse the writer
buffer for slot addresses before streaming starts. The 8 KiB build has
no spare 512-byte sector buffer. With RAMBOard, all 14 cache slots remain
available and $3C20–$3EFF (736 bytes) is unused in PC mode.

With the default controller fixes, the remaining contiguous space in the
PC code segment is as follows. This excludes separate gaps elsewhere in ROM.

| ROM | 8 KiB RAM | 16 KiB RAM |
|---|---:|---:|
| 318045-02 | 1181 bytes | 1095 bytes |
| JiffyDOS | 1 byte | 7 bytes |

[Covert Bitops Loader 3.06](https://github.com/cadaver/c64loader/tree/v3)
reads $FEA0 and $A6E9 to identify the 1581 in CBM mode. Both must retain
their original values ($FF and $38). The 16 KiB JiffyDOS VFAT writer
branches over $FEA0. The other builds stop before it, leaving a separate
95-byte gap at $FEA1–$FEFF on 318045-02 or 94 bytes at $FEA1–$FEFE on
8 KiB JiffyDOS.

All four builds place validation routines in three ROM gaps at
$C765–$C7C9, $CC02–$CCDA and $DC38–$DCE1 (488 bytes in total).
The JiffyDOS builds also use $DDF0–$DFFD for directory, character
conversion, positioning and fast transfers, leaving two bytes before $E000.
Fast transfer helpers occupy $C5F3–$C5FE, $CCEC–$CCFF, $FF42–$FF50,
$FFA1–$FFAA and $FFC8–$FFE8.

The packed FAT entry arithmetic was checked against
[Linux fatent.c](https://github.com/torvalds/linux/blob/master/fs/fat/fatent.c)
and [FatFs get_fat and put_fat](https://github.com/zephyrproject-rtos/fatfs/blob/master/ff.c).
The tests exercise the split entries at clusters 341 and 682.

#### JiffyDOS transfers in PC mode

JiffyDOS 1581 has separate fast paths for TALK and LISTEN. Its fast
loader follows CBM sector links. In PC mode the hooks at $E0F8, $E1D2
and $E1F8 route the data through the FAT stream. After the two address
bytes, the C64 fast loader transmits directly from the 512-byte sector
buffer. Each call to $E331 sends up to 256 bytes, ending at a page
boundary or EOF. The first page has 254 data bytes after the address.
The normal FAT reader prefetches the next byte and follows cluster links
between sectors. This keeps the writer buffer available.
CBM mode retains the original linked-sector loader.

#### 4 KiB LOAD and SAVE benchmarks

Times are in **emulated seconds** in PAL VICE. The monitor counts
985,248 cycles/s on C64 and C128 and 1,773,447 cycles/s on Plus/4.
Stock pairs the standard computer KERNAL with a 318045-02-based drive.
JiffyDOS pairs KERNAL 6.01 with drive DOS 6.0. Both drive ROMs include
the FAT12 patches. Speedup is stock time divided by JiffyDOS time,
calculated before rounding.

| Computer | Drive RAM | Disk | LOAD stock | LOAD JiffyDOS | Speedup | SAVE stock | SAVE JiffyDOS | Speedup |
|---|---:|---|---:|---:|---:|---:|---:|---:|
| C64 | 8 KiB | CBM | 8.45 | 1.05 | **8.04×** | 7.23 | 3.79 | **1.91×** |
| C64 | 8 KiB | FAT12 | 8.70 | 1.37 | **6.34×** | 7.72 | 4.33 | **1.78×** |
| C64 | 16 KiB | CBM | 7.84 | 0.46 | **17.00×** | 7.23 | 3.78 | **1.91×** |
| C64 | 16 KiB | FAT12 | 8.41 | 1.11 | **7.59×** | 7.75 | 4.31 | **1.80×** |
| C128 native | 8 KiB | CBM | 1.15 | 1.01 | **1.14×** | 5.34 | 4.08 | **1.31×** |
| C128 native | 8 KiB | FAT12 | 1.71 | 1.61 | **1.06×** | 5.90 | 4.63 | **1.27×** |
| C128 native | 16 KiB | CBM | 0.55 | 0.44 | **1.26×** | 5.34 | 4.08 | **1.31×** |
| C128 native | 16 KiB | FAT12 | 1.46 | 1.35 | **1.08×** | 5.90 | 4.63 | **1.27×** |
| Plus/4 | 8 KiB | CBM | 8.49 | 1.09 | **7.81×** | 8.90 | 4.23 | **2.10×** |
| Plus/4 | 8 KiB | FAT12 | 8.72 | 1.41 | **6.17×** | 9.51 | 4.75 | **2.00×** |
| Plus/4 | 16 KiB | CBM | 7.88 | 0.49 | **16.21×** | 8.91 | 4.26 | **2.09×** |
| Plus/4 | 16 KiB | FAT12 | 8.47 | 1.13 | **7.50×** | 9.49 | 4.81 | **1.97×** |

Each result is the median of runs 2–6. LOAD reads the same PRG each
time. On this CBM disk it fits on one side of track 39. With 16 KiB,
the repeated LOADs need no seeks because both the directory entry and
the data are cached. Larger files can still require head movement.
SAVE creates a new file each time. The manual gives the exact
[LOAD cycle counts](FAT12-USER-MANUAL.md#jiffydos-load-speed-on-cbm-and-fat12-disks)
and [SAVE cycle counts](FAT12-USER-MANUAL.md#jiffydos-save-speed-on-cbm-and-fat12-disks).
To reproduce them, build both FAT12 drive ROMs for each RAM size,
set `C64_KERNAL` and `C128_KERNAL` to your JiffyDOS ROM paths as shown
below, then run `python3 tests/fat12-load-bench.py`. Add `--save` for SAVE.

For Plus/4, build `xplus4` and select the matching JiffyDOS KERNAL.
The Plus/4 runs only need `PLUS4_KERNAL`.

```sh
export PLUS4_KERNAL="/path/to/JiffyDOS_Plus4_6.01_PAL.bin"
python3 tests/fat12-load-bench.py --plus4
python3 tests/fat12-load-bench.py --plus4 --save
```

With the NTSC KERNAL and `--ntsc` (1,789,772 cycles/s), Plus/4 FAT12
LOAD sped up by 6.33× with 8 KiB and 7.59× with 16 KiB. SAVE sped up
by 2.09× with either RAM size. After the last CBM SAVE and cache flush,
the Plus/4 benchmark lets the drive finish writing the directory before
VICE exits. This wait is outside the timed interval.

For SAVE (secondary address 1 in write mode), the drive stages data
and FAT sectors with $B4. The controller writes a dirty track side
before replacing it. The drive explicitly drains the last FAT side with
$A2 before publishing the directory entry, then writes the directory.
Other channels and directory writes still flush each sector immediately.
For the first 4098-byte PRG in the benchmark, the C64 JiffyDOS trace
showed 4 entries to $C600 instead of 16. Median SAVE time fell from
10,064,718 to 4,267,803 cycles with 8 KiB and from 10,064,710 to
4,250,207 cycles with 16 KiB.

#### C128 burst transfers

The native C128 KERNAL sends `U0` followed by $1F and the filename.
In PC mode the drive uses the FAT12 name parser and sector reader,
assembles 254-byte blocks at $1E00 and uses the ROM handshake and final
block routine. The first block includes the PRG load address. Close
data channels first. The writer and fastloader share this buffer.
Directory LOAD uses the regular IEC channel. CBM mode retains the original
burst loader.

Raw sector commands use the original burst routines. They require closed
file channels and invalidate the FAT mount. Before remounting at the root
or leaving PC mode, the drive flushes pending raw writes. In the 720 KiB
test the status was $20 on the original ROM and $A0 after `U0>M2`.
Bit 7 indicates a foreign format. Both responses reported 512-byte
sectors and success. Use QUERY DISK FORMAT ($0A) to obtain the actual
sector count before accessing nonstandard media.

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
into the DOS job buffer. JiffyDOS fast LOAD and native C128 burst LOAD
also use TREAD_DV (`$AA`) to read file data directly from the controller
buffer. This job keeps the directory slots valid and still returns the
controller buffer offset to the loader.

A logical write (`$90`) invalidates a slot only when both the logical track
and sector match. A dirty controller buffer flush (`$A2`) drops all slots
on the target cylinder, including for a forced burst dump. A SAVE that
updates the directory can therefore still require a trip back to track 40.
Physical reads, motor and LED controls, side selection, seeks and write
protect checks preserve the slots. Reset, RESTORE, formatting, raw writes
and buffer execution still invalidate the entire directory cache.

The filter occupies `$C1E7–$C264` in the unused half of the job table.
The branch at `$C0CA` accepts only codes with bit 7 set, so the first
entry read by `$C0E5` is at `$C267`.
Media-change handling also discards old data before DOS can
reuse the previous disk header. The [full-cylinder implementation notes](doc/TECHNICAL.md)
describe the optional two-sided track buffer.

## Testing in VICE

Build VICE with the supplied [1581 RAM and controller patch](vice-1581-ram-expansion.patch).
With the GTK3 VICE build dependencies installed:

```sh
git clone https://github.com/VICE-Team/svn-mirror.git vice
git -C vice checkout 157e7449f59c871687838986c3979f5abccd2b68
git -C vice apply ../vice-1581-ram-expansion.patch
# Also apply this patch for raw 737280-byte PC images
git -C vice apply ../vice-1581-pc720.patch
make vice-build
```

### CBM mode compatibility

Run `python3 tests/cache-jobs.py build/directory/*.bin` on 16 KiB
directory-cache builds. The VICE monitor tests the scanner before
dispatch, checking cache tags and the job code and slot in X and Y.
The test uses a disposable D81 and stops before executing each injected job.

Local PAL true-drive tests used D81 images with both 318045-02 and
JiffyDOS, each with 8 and 16 KiB of drive RAM. For each combination
we compared the original ROM with patches built with FAT12 disabled
and enabled. All 12 configurations passed directory reads, repeated
LOAD, SAVE and readback, SCRATCH, disk change, partition selection
and initialization. The tests allowed about 1.5 seconds of emulated
time between ejecting and inserting a disk.

All seven loader tests passed in each configuration (84 runs). Each
loaded its payload at least twice and checked every copy byte for byte.

* C64 Covert Bitops 3.06 used fast mode for both the uncompressed
  and Exomizer 3 examples.
* Krill v194 on C64, native C128 and Plus/4 handled a missing file
  between the two successful loads.
* The Parobek Plus/4 cartridge selected Covert on 318045-02 and
  SJL264 on JiffyDOS, as confirmed by execution traces.
* [Siz's I/O library v4](https://github.com/iszell/siziolib/tree/59147cc)
  ran its Plus/4 demo from `testdisk.d81`. The monitor confirmed execution
  of the 1581 serial 1-bit loader at drive address $0500. Two passes
  through B1 (raw) and E1 (Exomizer) each produced the original 8000-byte
  bitmap at $2000–$3F3F.

On a 16 KiB JiffyDOS drive, the second Parobek SJL264 LOAD of AMAUROTE
used to seek to DOS track 40 before reading data tracks 39, 38 and 37.
With the TREAD_DV fix, both SJL264 and ordinary IEC went straight to
track 39 with FAT12 compiled in or out. A separate 4 KiB SJL264 test
needed no seek on the second LOAD, even after 5.5 seconds of idle time.
Swapping in a disk with the same ID and filename returned the new data.
The [LOAD benchmark](tests/fat12-load-bench.py) checks that the five
repeat LOADs of its single-side CBM file issue no SEEK commands.

These results cover CBM disks only. GEOS 64 also reached the DeskTop
main loop in all 12 configurations with identical screenshots and driver
dumps. This boot test used a temporary correction to the GEOS 1581
driver because the original build also stalled with an unmodified drive ROM.

We also booted four original D81 releases on an unexpanded PAL Plus/4
with KERNAL 318004-05 and a single 1581 at device 8. The Plus/4 kept
its stock KERNAL even with JiffyDOS in the drive. These were the IEC
releases of Alpharay and Pets Rescue and the TED images from the
`plus4/sd2iec` directory of the Lykia release, without TCBM2SD patches.

| D81 | Completed loader transfers checked per ROM/RAM configuration | Data sectors |
|---|---:|---:|
| Alpharay | 8 through CF | 120 |
| Pets Rescue | 7 through GK | 190 |
| Lykia, disk 1 | 11 through AM | 265 |
| Lykia Prologue | 15 through CF | 315 |

All four started the same drive code at $0500. The VICE monitor traced
the two filename bytes at $0508 and $050D, captured $0700–$07FF at
$056F after each data sector read and counted completed transfers at
$05C1. We checked each buffer against the sector chain in the source
D81. These tests cover startup and subsequent loading during the intro
or menu, without testing gameplay, saves or later disks.

### PC mode tests

For PC images, build both `x64sc` and `x128`, then run `make test-fat12`
with dosfstools, mtools and `petcat` on PATH.
The [test](tests/fat12.py) uses a temporary directory, prints its path and
retains the VICE logs and disk copies. The PC patch maps raw images to the
true-drive MFM emulator. Use true drive emulation, since VICE's virtual
filesystem still assumes CBM DOS. Launch a disposable image with
`make run FAT12=1 RAMBOARD=0 DISK=copy.img` for the 8 KiB build.

In local x64sc tests, both RAM sizes passed on 318045-02 and JiffyDOS
using the standard C64 KERNAL. Checks covered directory traversal, OPEN,
repeated fragmented LOAD, SAVE, rename, scratch, disk change, CBM mode
restoration, rejection of a mismatched FAT, extraction by mtools and
`fsck.fat -n`. The validation test checks the repaired image byte for byte,
including a lost chain across a FAT sector boundary, an orphan cycle and
a bad cluster marker. It also checks that cross-linked files, an invalid
parent link, a live directory loop and unequal FATs leave the images
unchanged. A separate 8 KiB stock test recovered a lost cluster on a disk
with 36 nested directories and a multi-cluster directory containing VFAT
names. The repaired disk matched the original image byte for byte.
The [BASIC regression](tests/fat12.bas) covers sequential
I/O, concurrent channels, empty files, replacement, append, MD, RD and
quick format. It also seeks in a fragmented 70000-byte PRG opened with
`,S,R`, checks that a second reader keeps its position, rewinds after EOI
and verifies error 50 without consuming data.
The [update test](tests/fat12-update.bas) mixes GET#, PRINT# and P on
one channel, changes data across sector and cluster boundaries and checks
the result on the PC side. It also exercises VFAT creation, rename,
deletion, lookup by both names and a 255-character PC filename. Tests
compare mixed-case names in the returned PETSCII listing with mdir and
read a file using the opposite case. Directory assertions check the
reverse-video header, parent entry, cluster counts and shortened names.

The [full disk test](tests/fat12-full.bas) starts with one free cluster.
It checks failure on byte 1025 of a replacement, an exact fit, error 72
on further allocation, in-place updates and recovery after scratch.
It saves the running BASIC program, verifies it with and without secondary
address 1, then changes one byte in a REM line to trigger VERIFY ERROR.
A separate VICE check on all four PC ROMs verified a fragmented PRG at
$4000 using secondary address 1. Changing only the last byte at $4FFF
triggered VERIFY ERROR and the disk image remained byte-for-byte identical.
The [directory test](tests/fat12-slots.bas) fills the root and checks
VFAT names with too few or nonadjacent entries, failed rename and a
subdirectory growing across a cluster boundary. Both tests read channel
15 and check the resulting images with mtools and `fsck.fat -n`.

The [quick format test](tests/fat12-quick.bas) swaps a mounted PC disk
for a native D81 in PC mode. It checks error 75 and accepts error 20
only when the controller actually reports a missing sector header.
The monitor also simulates a missed
disk change by restoring the mounted flag and clearing the change flag.
Both disk images must remain byte-for-byte unchanged.
Separate 720 KiB images have mismatched FATs or two zeroed FATs and a
damaged root. The test expects mount error 74, then quick formats each
image, remounts it, checks the rebuilt metadata and compares the entire
data area with the original before running `fsck.fat -n`.

Run the [additional VICE tests](tests/fat12-edge.py) after building the
corresponding FAT12 ROM. They also require `mattrib` and `mtype` from mtools.

```sh
python3 tests/fat12-edge.py 0        # 318045-02, 8 KiB
python3 tests/fat12-edge.py 1        # 318045-02, 16 KiB
python3 tests/fat12-edge.py 0 jiffy  # JiffyDOS, 8 KiB
python3 tests/fat12-edge.py 1 jiffy  # JiffyDOS, 16 KiB
```

To test with your own JiffyDOS host ROMs, set the following variables
before running the Python tests. Unset them to use the VICE defaults.

```sh
export C64_KERNAL="$PWD/rom/JiffyDOS_C64.bin"
export C128_KERNAL="$PWD/rom/JiffyDOS_C128.bin"
python3 tests/fat12.py jiffy
python3 tests/fat12-edge.py 0 jiffy
python3 tests/fat12-edge.py 1 jiffy
```

The C64 and C128 JiffyDOS 6.01 KERNALs passed the FAT12 file tests
with both drive ROM families and both RAM sizes. Native C128 tests
included burst LOAD, VERIFY and BASIC 7.0 file commands.

With JiffyDOS 6.01 on the C64 and a JiffyDOS drive, the fast loader
does not call $FFE1 during the transfer. The test sets STKEY after
257 bytes, checks the complete payload and verifies 17 calls to $E331
for 4096 bytes (254, fifteen blocks of 256, then two bytes).
Compared with the byte-at-a-time version in `0b66018`, median repeat
LOAD time fell from 2,282,704 to 1,350,534 cycles with 8 KiB and from
2,003,463 to 1,091,627 with 16 KiB. Separate tests with both RAM sizes
checked PRGs from 3 to 4098 bytes, including lengths 511 through 515.
A separate monitor test streamed 66,045 payload bytes through a 16 KiB
window at $4000, resetting the C64 destination pointer at each wrap.
Both drives returned the complete payload across the 64 KiB boundary.
On a native D81 the original and patched JiffyDOS drives both loaded a
4096-byte payload, saved 256 bytes and loaded them back.

With the standard KERNAL, all four builds passed. The monitor sets
the KERNAL STOP latch at $FFE1 after the first 257 bytes, verifies a partial transfer and retries
LOAD immediately on C64 and C128. The tests also cover write-protected
images, FAT attributes, BASIC 7.0 file commands, 40 seeded file operations
and 40 VFAT names sharing the same first 16 characters. The latter
check includes opening files around the transition from #Z to #10.

Additional manual tests on all four builds used a temporary VICE build
that inverted bit 0 of the data CRC in `drive/iec/fdd.c` before emitting
the low CRC byte of one 512-byte sector. The image itself was unchanged.
With the first file at LBA 14, faults at LBA 0, 1 or 7 caused error 20
at mount, 9 or 14 at OPEN, and 18 or 22 on a seek to byte 2048.
A mid-LOAD CRC fault on LBA 18 produced drive error 20. The stock C64 KERNAL
kept retrying until RUN/STOP. Native C128 burst returned with carry set.
Both could then load another file on a good track side without a reset.
On the C64 with JiffyDOS at both ends, the same fault gave ST=$42
and BASIC reported `?LOAD ERROR`. Machine code should check READST
even if LOAD returns with carry clear. The next LOAD from a good track
side succeeded with both RAM sizes.
During C64 JiffyDOS SAVE, a CRC fault at LBA 27 returned drive error
20 with both RAM sizes. The two FATs and root were unchanged and
`fsck.fat -n` found no errors. Native C128 JiffyDOS tests also verified
V reclaiming an orphan, V0, rename, scratch, MD, CD, RD and I. RD gave
71 on a nonempty directory and 00 after removing its child.
On a write-protected disk, V returned 00 for a clean volume and 26 when
an orphan cluster required a FAT write. A PETSCII graphics filename
($B0 $C0 $AE followed by .TXT) returned 33 and left the disk unchanged.

The [C128 regression](tests/fat12_burst.py) uses a native
[KERNAL client](tests/fat12-burst.asm) in x128. It compares CBM LOAD,
QUERY DISK FORMAT, physical reads on both sides and a final-sector
write against the original ROM. It checks the entire disk after a raw
write followed immediately by a FAT12 LOAD. File tests include the
254-byte boundary, a fragmented PRG in a subdirectory, VERIFY, wildcard
lookup, missing and undersized files, recovery and the directory listing.
Separate x128 runs on all four PC builds checked a 4096-byte payload
using BASIC 7.0 `BANK 0:LOAD"OTHER.PRG",8,1` and a $9F burst request
for the VFAT name `Test Long.seq`. The latter returned $1F, $04 and
all six bytes of the file. The two bytes at the start of the first
block are excluded from the count, as in the original loader.
Changing only the last byte in RAM gave KERNAL status $50 on VERIFY
in each build and left both memory and disk unchanged by the comparison.
In a separate native D81 test, all four builds matched their original
ROMs byte for byte on QUERY DISK FORMAT, physical reads from both sides,
a physical write, DUMP TRACK CACHE and the final D81 image.

A separate stock 8 KiB
test read offset 499999 and checked errors 64 and 70.
The stock 8 KiB build also formatted a blank IMG, verified
the fill pattern and read all 1440 tagged sectors byte-for-byte.
Additional full formats with an emulated WD1772 and J1 open (16 KiB
stock and both JiffyDOS builds) produced the same IMG as the 8 KiB
stock build on WD1770. A separate 8 KiB test filled a subdirectory,
extended it with MD, and confirmed that replacement of a file open for
reading returned 70 and preserved the original bytes.

Both stock-based PC builds also passed the CBM directory,
file, media change, reset and partition checks from the read benchmark.
The 8 KiB PC build includes the media-change hooks without the RAMBOard
cache. These are emulator results. Real drives remain untested.

### Additional FAT12 compatibility tests

The [media test](tests/fat12-media.py) boots a native C128 with an empty
1581 at device 9. It inserts a writable disk, a locked disk and another
writable disk, allowing about 1.49 seconds of emulated time both without
a disk and after insertion. BLOAD must read the same 4096 bytes each
time. BSAVE must return 00, 26 and 00 and leave the locked image intact.
The original FAT12 patch retained an old write-protect result at $01FA
after booting with an empty drive. The first SAVE could fail with 20
even when LOAD worked. PC mode now uses the native DETWP routine at
$8EF8 to refresh that byte when setting up the disk geometry.

Run these examples from the repository root. For stock KERNALs, unset
the host ROM variables. For matched JiffyDOS tests, set both as above.

```sh
python3 tests/fat12-media.py 0
python3 tests/fat12-media.py 1
# With C64_KERNAL and C128_KERNAL set to JiffyDOS 6.01
for ram in 0 1; do
    python3 tests/fat12-media.py "$ram" jiffy
    python3 tests/fat12-wedge.py "$ram"
    python3 tests/fat12-edge.py "$ram" jiffy --stress
done
python3 tests/fat12-load-bench.py --ntsc
python3 tests/fat12-load-bench.py --ntsc --save
```

The [wedge test](tests/fat12-wedge.py) types JiffyDOS commands on C64
and native C128. It checks directory changes, SAVE, rename, LOAD,
scratch and device 8 to 9 copying with `@X9` and `*"TEST.PRG"PRG`.
It compares the source and destination with the original PRG.
The edge test covers secondary addresses 0–14, three readers alongside
a writer, error 70 on a fourth reader and reuse after CLOSE. It also
checks a literal `#1` and a PC name matching a generated shortcut.
`--stress` increases the seeded sequence from 40 to 320 operations in
one BASIC session. The monitor records the status of each operation
and the host checks the final files against a model.

Additional VICE results on disposable images:

- Both C64 and C128 passed NTSC LOAD and SAVE with matched stock and
  JiffyDOS pairs on both disk formats and RAM sizes. The C128 test used
  the same 6.01 KERNAL as PAL. Native BLOAD and BSAVE worked in bank 1.
  A burst load followed by GO64 and a C64 LOAD returned identical data.
- JiffyDOS on C64 and C128 worked with devices 9, 10 and 11. Two
  16 KiB drives copied a 4098-byte PRG from CBM to FAT12, FAT12 to
  CBM and FAT12 to FAT12. Plus/4 passed DIRECTORY, LOAD, DSAVE and
  DLOAD with stock and region-specific JiffyDOS KERNALs on PAL and NTSC.
  Stock C16 and a VIC-20 with 24 KiB expansion passed LOAD and SAVE.
- CBM FileBrowser 1.6 on C64 listed the volume, opened a subdirectory,
  returned to its parent and launched a BASIC program that read a
  second file. Its empty `CD:` at startup triggered error 33 in the
  monitor. The browser continued normally.
- All four builds switched CBM → FAT12 → CBM → FAT12 → CBM with
  directory reads, SAVE, LOAD and SCRATCH. A native partition and
  both roots held different data under the same name. Invalid VFAT
  checksums, missing slots and an orphaned long name left the valid
  8.3 entries readable and the image unchanged.
- Images from mkfs.fat, mformat and the [FreeDOS 1.3 Floppy Edition](https://www.ibiblio.org/pub/micro/pc-stuff/freedos/files/distributions/1.3/official/FD13-FloppyEdition.zip)
  were readable. The C64 listed all eleven 720 KiB FreeDOS disks
  and read one complete file per disk through a sequential channel.
  The bytes matched mtools and all images remained unchanged.
- All four builds saved a 24 KiB payload across a gap in the free
  space. C64 JiffyDOS wrote a 128 KiB stream in two extents with both
  RAM sizes. In both tests the saved bytes and the intervening file
  matched the originals.
- A temporary VICE build injected a WD1770 record-not-found
  error during SAVE on the first FAT, second FAT and root directory
  writes separately. All six cases reported 20. The first FAT failure
  left a consistent filesystem. The second left different FATs.
  A failed directory write left five unreferenced clusters.

### Hardware checks

For the hardware session, record the controller and J1 position, then
compare long seeks and repeated directory reads with the original ROM.
Check head movement and cache consistency after writes and disk changes.
Test precompensation on both sides of the cylinder 42/43 boundary.
Use disposable DD disks for full formatting and PC round trips in both
directions. Repeat SAVE and VERIFY with a JiffyDOS host and drive.

Use `make run DISK=mydisk.d81` or `make run-jiffy DISK=mydisk.d81`
with a disposable disk image. The default is the local `tests/fixtures/test.d81`. Both targets select a true 1581 at device 8 and enable
`-drive8ram2000` by default. Use `RAMBOARD=0` to disable it. Rebuild VICE if you previously applied the RAM-only patch.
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
