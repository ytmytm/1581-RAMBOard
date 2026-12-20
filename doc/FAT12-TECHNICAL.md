# 1581 FAT12 implementation and VICE tests

For disk preparation, file commands and BASIC examples, see the
[FAT12 User Manual](../FAT12-USER-MANUAL.md). Run the commands below from
the repository root after [setting up VICE](../README.md#testing-in-vice).

## Disk geometry and memory layout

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

## Directory entries and file updates

The drive stores 8.3 names with independent lower-case flags for the base
and extension, for example `plain.TXT`. A component with mixed case such
as `MixEd.Bin`, spaces or a longer name gets one or two VFAT slots and a
checked DOS alias such as `MIXED~01.BIN`. The alias counter runs from 01
through 99. A new VFAT file appears empty at OPEN. CLOSE commits data and
size. Rename involving VFAT needs space for a new group of entries. Scratch
and RD remove associated VFAT slots. An invalid sequence or checksum
protects the associated short entry against changes. The root has 112
slots including the volume label. Subdirectories grow by one cluster.

A byte seek walks the validated cluster chain from its start using the
in-memory FAT and requests only the target sector from the controller.
Skipped file data never crosses IEC. A dirty sector is written on a
sector change, successful seek or CLOSE. In-place changes can reach disk
before CLOSE. CLOSE commits any increase in file size.

## FAT timestamps

The drive has no real-time clock. In PC mode, the ROM uses the fixed
local time **2026-12-19 12:00:00** for new files, directories and volume
labels. Writes to existing files preserve the original creation timestamp
and set the modification time and access date at CLOSE, even for an
overwrite that keeps the file size. Reading (including through A or M) and
renaming preserve existing timestamps. FAT stores only a date for access.
The constants `fixedDate` and `fixedTime` are in [fat12.asm](../fat12.asm).

## Validation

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

## Formatting and write safety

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

## JiffyDOS transfers in PC mode

JiffyDOS 1581 has separate fast paths for TALK and LISTEN. Its fast
loader follows CBM sector links. In PC mode the hooks at $E0F8, $E1D2
and $E1F8 route the data through the FAT stream. After the two address
bytes, the C64 fast loader transmits directly from the 512-byte sector
buffer. Each call to $E331 sends up to 256 bytes, ending at a page
boundary or EOF. The first page has 254 data bytes after the address.
The normal FAT reader prefetches the next byte and follows cluster links
between sectors. This keeps the writer buffer available.
CBM mode retains the original linked-sector loader.

For SAVE (secondary address 1 in write mode), the drive stages data
and FAT sectors with $B4. The controller writes a dirty track side
before replacing it. The drive explicitly drains the last FAT side with
$A2 before publishing the directory entry, then writes the directory.
Other channels and directory writes still flush each sector immediately.
For the first 4098-byte PRG in the benchmark, the C64 JiffyDOS trace
showed 4 entries to $C600 instead of 16. Median SAVE time fell from
10,064,718 to 4,267,803 cycles with 8 KiB and from 10,064,710 to
4,250,207 cycles with 16 KiB.

## C128 burst transfers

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

## 4 KiB LOAD and SAVE benchmarks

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
[LOAD cycle counts](../FAT12-USER-MANUAL.md#jiffydos-load-speed-on-cbm-and-fat12-disks)
and [SAVE cycle counts](../FAT12-USER-MANUAL.md#jiffydos-save-speed-on-cbm-and-fat12-disks).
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

## PC mode tests

For PC images, build both `x64sc` and `x128`, then run `make test-fat12`
with dosfstools, mtools and `petcat` on PATH.
The [test](../tests/fat12.py) uses a temporary directory, prints its path and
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
The [BASIC regression](../tests/fat12.bas) covers sequential
I/O, concurrent channels, empty files, replacement, append, MD, RD and
quick format. It also seeks in a fragmented 70000-byte PRG opened with
`,S,R`, checks that a second reader keeps its position, rewinds after EOI
and verifies error 50 without consuming data.
The [update test](../tests/fat12-update.bas) mixes GET#, PRINT# and P on
one channel, changes data across sector and cluster boundaries and checks
the result on the PC side. It also exercises VFAT creation, rename,
deletion, lookup by both names and a 255-character PC filename. Tests
compare mixed-case names in the returned PETSCII listing with mdir and
read a file using the opposite case. Directory assertions check the
reverse-video header, parent entry, cluster counts and shortened names.

The [full disk test](../tests/fat12-full.bas) starts with one free cluster.
It checks failure on byte 1025 of a replacement, an exact fit, error 72
on further allocation, in-place updates and recovery after scratch.
It saves the running BASIC program, verifies it with and without secondary
address 1, then changes one byte in a REM line to trigger VERIFY ERROR.
A separate VICE check on all four PC ROMs verified a fragmented PRG at
$4000 using secondary address 1. Changing only the last byte at $4FFF
triggered VERIFY ERROR and the disk image remained byte-for-byte identical.
The [directory test](../tests/fat12-slots.bas) fills the root and checks
VFAT names with too few or nonadjacent entries, failed rename and a
subdirectory growing across a cluster boundary. Both tests read channel
15 and check the resulting images with mtools and `fsck.fat -n`.

The [quick format test](../tests/fat12-quick.bas) swaps a mounted PC disk
for a native D81 in PC mode. It checks error 75 and accepts error 20
only when the controller actually reports a missing sector header.
The monitor also simulates a missed
disk change by restoring the mounted flag and clearing the change flag.
Both disk images must remain byte-for-byte unchanged.
Separate 720 KiB images have mismatched FATs or two zeroed FATs and a
damaged root. The test expects mount error 74, then quick formats each
image, remounts it, checks the rebuilt metadata and compares the entire
data area with the original before running `fsck.fat -n`.

Run the [additional VICE tests](../tests/fat12-edge.py) after building the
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

The [C128 regression](../tests/fat12_burst.py) uses a native
[KERNAL client](../tests/fat12-burst.asm) in x128. It compares CBM LOAD,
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

The [media test](../tests/fat12-media.py) boots a native C128 with an empty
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

The [wedge test](../tests/fat12-wedge.py) types JiffyDOS commands on C64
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
