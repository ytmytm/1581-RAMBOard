# Commodore 1581 RAM expansion: VICE performance tests

The directory-only ROM gave the shortest total time in the shuffled workloads. Relative to stock, it reduced LOAD time by **19.75% for 512-byte files**, **1.61% for 12 KiB files**, and **1.09% for Turrican II after startup**. Its largest gain was a 79.13% reduction when looking up the last one-byte file in a 160-entry directory for the second time. Its first directory LOAD on the small test disk took 2.71% longer than stock.

## Setup and units

All four configurations used a PAL C64 with the stock KERNAL, true 1581 drive emulation, and 8 KiB of expansion RAM at `$2000–$3FFF`. The patched VICE build is based on `157e7449f59c871687838986c3979f5abccd2b68`. The monitor stopwatch counted emulated C64 cycles around each KERNAL LOAD, including IEC transfer. Each ROM started a workload fresh and retained drive state between LOADs. Lower cycle counts are faster. Percentages give the change in elapsed time relative to stock for the same workload.

Cycle tables end with totals and a time factor calculated as the column total
divided by the stock total. Stock is 1.000, values below 1 are faster and
values above 1 are slower. Factors use sums of cycles, including each
operation in the table once. Swap probes have their own totals. The separate
directory-only write experiment has no stock baseline, so it shows totals only.

| ROM label | Drive behavior |
|---|---|
| Stock | Commodore 318045-02; standard one-side track buffer |
| Cylinder | Full-cylinder patch; reads both sides on a miss |
| Directory | Standard track buffer plus 31 directory-track sector slots |
| Combined | Full-cylinder cache plus 11 directory-track sector slots |

The published cache benchmarks use drive firmware from commit `50b19bd`,
before the WD1772 step-rate, write precompensation and JiffyDOS interrupt
changes. Directory and combined modes invalidate the affected sector slot
on a logical write. The RAM-only VICE patch used a WD1770 with the ROM
taking the open-J1 path, giving **12 ms per step**. The current emulator
defaults to a WD1770 with J1 closed (6 ms). Selecting a WD1772 with J1 open
gives 12 ms on stock DOS and 3 ms on the current default patch. Those
differences affect workloads that move the head.

## Directory and file operations

The first three rows are consecutive operations on a D81 with one 16 KiB file. The fourth times a second LOAD of the last one-byte file on a 160-entry image. The final two rows time directory listings after saving and scratching an additional file on that image.

| Operation | Stock cycles | Cylinder cycles | Directory cycles | Combined cycles |
|---|---:|---:|---:|---:|
| First directory | 993,987 | 1,210,817 | 1,020,938 | 1,217,898 |
| 16 KiB PRG | 31,800,795 | 32,548,462 | 31,773,963 | 32,536,900 |
| Directory after PRG | 535,884 | 1,541,744 | 220,332 | 219,980 |
| Second LOAD of file 160 | 1,090,650 | 1,274,659 | 227,671 | 1,250,461 |
| Large directory after SAVE | 10,944,501 | 10,230,505 | 10,925,228 | 11,938,486 |
| Large directory after SCRATCH | 10,645,335 | 11,901,296 | 10,154,846 | 11,881,463 |
| **Total cycles** | **56,011,152** | **58,707,483** | **54,322,978** | **59,045,188** |
| **Time factor vs. stock** | **1.000** | **1.048** | **0.970** | **1.054** |

The second listing took 58.88% less time than stock in directory-only mode. For file 160, combined mode took 14.65% longer than stock. After SCRATCH, directory-only mode listed the large directory in 4.61% less time than stock.

With the stock C64 KERNAL and a JiffyDOS drive ROM, the same sequence produced the following cycle counts. The baseline column repeats the unpatched Commodore ROM measurements for these operations.

| Operation | Commodore stock cycles | JiffyDOS directory | JiffyDOS combined |
|---|---:|---:|---:|
| First directory | 993,987 | 1,020,487 | 1,217,959 |
| 16 KiB PRG | 31,800,795 | 31,795,705 | 32,534,768 |
| Directory after PRG | 535,884 | 220,123 | 219,494 |
| Second LOAD of file 160 | 1,090,650 | 227,975 | 1,274,625 |
| Large directory after SAVE | 10,944,501 | 10,945,842 | 11,938,470 |
| Large directory after SCRATCH | 10,645,335 | 10,166,646 | 11,881,406 |
| **Total cycles** | **56,011,152** | **54,376,778** | **59,066,722** |
| **Time factor vs. stock** | **1.000** | **0.971** | **1.055** |

A separate directory-only run started each disk with a directory LOAD, a file LOAD (the 16 KiB PRG or F159), and a second directory LOAD. The monitor then timed SAVE, a directory listing, SCRATCH and another listing.

| Operation | One-file disk (cycles) | 160-file disk (cycles) |
|---|---:|---:|
| SAVE NEW | 2,205,386 | 3,883,947 |
| Directory after SAVE | 285,647 | 10,885,617 |
| SCRATCH NEW | 1,130,762 | 2,017,998 |
| Directory after SCRATCH | 220,260 | 10,103,530 |
| **Total cycles** | **3,842,055** | **26,891,092** |

## Shuffled file access

Every ROM used the same file order within each workload (random seed 1581). The totals include only the timed file LOADs.

| Workload | Stock cycles | Cylinder cycles (change) | Directory cycles (change) | Combined cycles (change) |
|---|---:|---:|---:|---:|
| 32 × 512 B | 59,494,138 | 71,011,333 (+19.36%) | 47,745,298 (-19.75%) | 63,669,051 (+7.02%) |
| 20 × 12 KiB | 493,658,953 | 518,914,703 (+5.12%) | 485,721,907 (-1.61%) | 515,189,590 (+4.36%) |
| Turrican II, historical all-file shuffle | 535,949,540 | 561,706,616 (+4.81%) | 530,669,779 (-0.99%) | 552,988,809 (+3.18%) |
| **Total cycles** | **1,089,102,631** | **1,151,632,652** | **1,064,136,984** | **1,131,847,450** |
| **Time factor vs. stock** | **1.000** | **1.057** | **0.977** | **1.039** |

- **Short synthetic files.** The 32 files were sampled without replacement from 160 entries. Their entries occupied 16 directory sectors. Each file occupied three blocks.
- **Long synthetic files.** One file was chosen from each of 20 distinct directory sectors (T40/S3–S22). Entry 20 (`F019`) was in T40/S5 and entry 40 (`F039`) in T40/S7 on disk A. Each measured PRG had 12 KiB of payload in 49 linked blocks, used both sides, and crossed at least one cylinder boundary. The test checked these properties on both images.
- **Historical Turrican II all-file shuffle.** All 16 PRGs on the original image were loaded once, totaling 271,470 payload bytes. Their entries occupied T40/S3–S5. For the 250-byte high-score file the directory-only ROM saved 18.47%; for the 36,905-byte intro it saved 0.39%. These are ordinary KERNAL LOADs measured on a copy of the game disk. Gameplay and any custom loader were outside the benchmark.

### Turrican II after startup

Each ROM boots with the disk attached. The test first loads `TURRICAN II` and
`TURRICAN 2 INTRO` once, in directory order. These 54,939 bytes are reported
as startup cost. The next 14 LOADs cover the remaining 216,531 bytes once
each in a seeded shuffle. Drive and cache state carry over from startup.
The gameplay column measures KERNAL file I/O under this access pattern.

| Phase | Stock | Cylinder | Directory | Combined |
|---|---:|---:|---:|---:|
| Startup: 2 LOADs (cycles) | 107,276,553 | 111,473,537 | 107,041,580 | 111,004,989 |
| Gameplay: 14 LOADs (cycles) | 428,534,395 | 449,196,194 | 423,844,609 | 441,373,731 |
| **Total cycles** | **535,810,948** | **560,669,731** | **530,886,189** | **552,378,720** |
| **Time factor vs. stock** | **1.000** | **1.046** | **0.991** | **1.031** |

### Physical head movement between file LOADs

Two runs started with disk A from the 12 KiB fixture attached, one with F019 as the first LOAD and one with F039. Neither run listed the directory first. F019's entry is at T40/S5 and its data runs from T37 to T36. F039's entry is at T40/S7 and its data runs from T34 to T33. Both files stay on the same side of cylinder 40, so a visit to T40 is distinguishable from travel between their data tracks.

| Second LOAD on a fresh boot | Stock head route | Directory-only head route | Stock cycles | Directory-only cycles |
|---|---|---|---:|---:|
| F039 after F019 | 36 → 40 → 33 (11 steps) | 36 → 33 (3 steps) | 24,303,873 | 23,900,449 |
| F019 after F039 | 33 → 40 → 36 (11 steps) | 33 → 37 → 36 (5 steps) | 24,293,594 | 23,934,606 |
| **Total cycles** | — | — | **48,597,467** | **47,835,055** |
| **Time factor vs. stock** | — | — | **1.000** | **0.984** |

Each route shows the start, direction changes and end in one-based D81 track numbers. The first LOAD visited T40 with both ROMs. On the second LOAD the directory-only ROM skipped T40 in both orders, including the first access to the other file. Two further alternating LOADs in the F019-first run reproduced the same routes. All twelve LOADs across both ROMs returned the expected 12 KiB byte for byte.

The trace used GDB on VICE's `fdd_seek_pulse` in `vice/vice/src/drive/iec/fdd.c`. At each motor-on pulse it logged the current physical cylinder (`drv->track + 1` in D81 numbering) and step direction. Each resulting position was checked against the next pulse. Breakpoints on `mon_stopwatch_reset` delimited the LOADs. A directory-sector miss can still require a return to T40. A file on the opposite side of cylinder 40 can also require passing through it on the way to the data.

## Correctness and media changes

After SAVE and SCRATCH, the 160-file directory listings matched the stock listings byte for byte. The directory benchmark also checked the loaded 16 KiB byte for byte, directory contents, SAVE/readback, SCRATCH, an immediate same-ID media change, partition creation and formatting, return to the root, initialization, drive reset, and errors for a missing file and an empty drive.

Each synthetic shuffled run continued with ten additional LOADs covering warm-up and four immediate swaps (A→B→A→B→A). Both disks used ID 81 and matching names and sizes, with different contents and half the names exchanged in adjacent pairs. The first LOAD after each swap repeated the last filename. All **168 short-file payloads** and **120 long-file payloads** matched the expected disk and file across the four ROMs. All 64 game payloads and their KERNAL end addresses were verified in each of the two Turrican II experiments. The swap probes are excluded from the performance totals.

### Native CBM partitions

The dedicated partition regression uses a fresh D81 per ROM, creates P
at T1/S0 and Q at T8/S0, each 240 logical blocks long, selects each with
`/0:P` or `/0:Q`, and formats it with `N:PVOL,81` or `N:QVOL,81`.
Creation uses the native binary parameters. For example, P is created
by the bytes `2f 30 3a 50 2c 01 00 f0 00 2c 43`.

The root and both partitions contain a 16 KiB file named SAME with
different contents. Each partition also receives a second 16 KiB file.
The test checks SAVE/LOAD byte for byte, directory contents, alternating
P/root/Q selections, SCRATCH within P, initialization, drive reset and
re-entry to Q after reset. Initialization returns to the root, matching
the unpatched drive ROM. The checks include DOS status-channel reads
after every operation.

| Drive ROM | Original | Directory cache | Combined cache |
|---|---|---|---|
| Commodore 318045-02 | PASS | PASS | PASS |
| JiffyDOS 1581 | PASS | PASS | PASS |

Each configuration passed 41 DOS status checks and 17 payload/directory
checks in true-drive VICE with expansion RAM enabled. The directories
were confirmed at T1/S3 and T8/S3 in the resulting images. These are
compatibility tests of two sibling partitions. Nested partitions and
hardware operation were outside this test.

Run `python3 tests/partitions.py` for Commodore DOS, or add `--jiffy`
to include your private `rom/JiffyDOS_1581.bin`. The script assembles the
patched ROMs, creates disposable images and retains monitor logs and
read-back data in the printed temporary directory.

### Controller and J1 checks with the current emulator patch

`tests/step-rate.sh` measures a seek from physical cylinder 39 to 10 on
a generated D81. The monitor reads the 2 MHz **drive** stopwatch at
`$CE89` and `$CE8F`. The counts include command and polling overhead.
These measurements use Commodore DOS and the default directory build.

| Controller | J1 | Stock cycles | Patched cycles | Step time (stock → patched) |
|---|---|---:|---:|---|
| WD1770 | Closed | 348,081 | 348,102 | 6 → 6 ms |
| WD1770 | Open | 696,121 | 1,740,066 | 12 → 30 ms |
| WD1772 | Open | 696,121 | 174,061 | 12 → 3 ms |
| WD1772 | Closed | 348,081 | 348,102 | 6 → 6 ms |

Automatic J1 selection matched the closed WD1770 and open WD1772 runs.
During the immediate same-ID swap at 6 ms, stock DOS returned the old
`BENCH` title with the new `ALTERNATE` file. The regression reports that
exact stock listing as an expected failure. Both patched variants returned
the complete `OTHER` listing on the first read.

## Reproducing the measurements

Run from the project root with the patched VICE build and KickAssembler available.
The directory, partition and synthetic random-read tests generate their own
images and payloads. Supply your own game image for the Turrican II workload
using `--game-image`; `tests/fixtures/` holds local inputs and is ignored by Git.

To reproduce the published Commodore DOS directory benchmark with the
[current VICE patch](vice-1581-ram-expansion.patch), run

```sh
make test WD177X=1770 J1=0 WD1772_FAST=0 PRECOMP_FIX=0
```

This reproduced all 18 recorded cycle counts for stock, directory and
combined. For a cache-only comparison at 6 ms, run `make test WD177X=1770`.
Use `make test WD177X=1772` to include the faster seek rate. For historical
JiffyDOS results, use the original firmware source from `50b19bd` since
the current JiffyDOS build always applies the interrupt change.

The Python workloads below assemble `rampatch.asm` directly and launch
VICE with its defaults. To repeat the historical timings, use a separate
copy of the project at `50b19bd` with that revision's RAM-only VICE patch
and the indicated workload script. Running a historical script alone in
a current checkout still uses the current firmware and emulator.

| Workload | Command or historical revision |
|---|---|
| Directory, 16 KiB file, file 160 and directory after SAVE/SCRATCH | Use the command above for stock, directory and combined. For cylinder use the same sequence with the `CACHE=cylinder` ROM and the same options. |
| Shuffled 512-byte files | `git show 19fdd01:tests/random-read.py \| python3 -` |
| Shuffled 12 KiB files | `python3 tests/random-read.py` |
| Turrican II, startup followed by gameplay | `python3 tests/random-read.py --game-image tests/fixtures/Turrican_2_1992_Rainbow_Arts.d81` |

For the all-file shuffle workload, run `git show 6a30f1d:tests/random-read.py | python3 - --game-image tests/fixtures/Turrican_2_1992_Rainbow_Arts.d81`.

Game image SHA-256: `2a97c071c1f71a76e44e7443bab6111c22c96d0840eb02139103521247d005d1`.

## 64'er Floppy-Speed-Test

The following are new PAL VICE runs of the 64'er-Magazin **Floppy-Speed-Test**.
Each run used the same 1581 with 8 KiB expansion enabled, a fresh copy of
the same writable D81, and the full test including formatting. The four
columns in each table vary only the drive ROM patch. “Unpatched” means the
original ROM of the drive family named above that table.

Each cell shows **time (minutes:seconds.tenths) / the program's factor**.
Shorter times and higher factors are better. The last row is the overall
factor displayed by the program. These are the program's rounded readings;
the KERNAL LOAD tables elsewhere in this report use the VICE cycle stopwatch.

### Commodore C64 KERNAL, Commodore 1581 ROM

| Operation | Unpatched | Directory only | Cylinder only | Combined |
|---|---:|---:|---:|---:|
| Format | 01:37.5 / 0.76 | 01:37.5 / 0.76 | 01:37.5 / 0.76 | 01:37.5 / 0.76 |
| Program SAVE | 01:10.3 / 1.95 | 01:10.3 / 1.95 | 01:11.3 / 1.92 | 01:11.4 / 1.92 |
| Program LOAD | 01:40.9 / 1.26 | 01:40.9 / 1.26 | 01:45.4 / 1.2 | 01:45.4 / 1.2 |
| SEQ write | 00:39.4 / 2.18 | 00:39.5 / 2.18 | 00:40.1 / 2.14 | 00:40.2 / 2.14 |
| SEQ read | 00:58.9 / 1.29 | 00:58.9 / 1.29 | 01:00.9 / 1.25 | 01:00.9 / 1.25 |
| REL create | 00:17.8 / 6.63 | 00:17.4 / 6.78 | 00:25.8 / 4.59 | 00:25.0 / 4.72 |
| Validate | 00:11.9 / 5.55 | 00:11.3 / 5.84 | 00:13.5 / 4.89 | 00:12.4 / 5.32 |
| Scratch files | 00:13.8 / 5 | 00:13.8 / 5 | 00:16.9 / 4.08 | 00:16.8 / 4.11 |
| Data transfer | 01:05.0 / 1.11 | 01:05.1 / 1.11 | 01:05.0 / 1.11 | 01:05.0 / 1.11 |
| **64'er-Faktor** | 2.7 | 2.8 | 2.4 | 2.4 |

### Commodore C64 KERNAL, JiffyDOS 1581 ROM

| Operation | Unpatched | Directory only | Cylinder only | Combined |
|---|---:|---:|---:|---:|
| Format | 01:37.5 / 0.76 | 01:37.5 / 0.76 | 01:37.5 / 0.76 | 01:37.5 / 0.76 |
| Program SAVE | 01:10.3 / 1.95 | 01:10.3 / 1.95 | 01:11.4 / 1.92 | 01:11.4 / 1.92 |
| Program LOAD | 01:40.9 / 1.26 | 01:40.8 / 1.26 | 01:45.4 / 1.2 | 01:45.4 / 1.2 |
| SEQ write | 00:39.4 / 2.18 | 00:39.4 / 2.18 | 00:40.2 / 2.14 | 00:40.2 / 2.14 |
| SEQ read | 00:58.9 / 1.29 | 00:58.9 / 1.29 | 01:00.9 / 1.25 | 01:00.9 / 1.25 |
| REL create | 00:17.8 / 6.63 | 00:17.5 / 6.74 | 00:25.7 / 4.61 | 00:25.0 / 4.72 |
| Validate | 00:11.9 / 5.55 | 00:11.3 / 5.84 | 00:13.5 / 4.89 | 00:12.4 / 5.32 |
| Scratch files | 00:13.8 / 5 | 00:13.8 / 5 | 00:16.9 / 4.08 | 00:16.8 / 4.11 |
| Data transfer | 01:05.0 / 1.11 | 01:05.1 / 1.11 | 01:05.0 / 1.11 | 01:05.0 / 1.11 |
| **64'er-Faktor** | 2.7 | 2.8 | 2.4 | 2.4 |

### JiffyDOS C64 KERNAL, Commodore 1581 ROM

| Operation | Unpatched | Directory only | Cylinder only | Combined |
|---|---:|---:|---:|---:|
| Format | 01:37.5 / 0.76 | 01:37.5 / 0.76 | 01:37.5 / 0.76 | 01:37.5 / 0.76 |
| Program SAVE | 01:25.2 / 1.61 | 01:25.2 / 1.61 | 01:26.3 / 1.59 | 01:26.3 / 1.59 |
| Program LOAD | 01:41.0 / 1.26 | 01:41.0 / 1.26 | 01:45.6 / 1.2 | 01:45.6 / 1.2 |
| SEQ write | 00:48.2 / 1.78 | 00:48.2 / 1.78 | 00:49.0 / 1.76 | 00:49.0 / 1.76 |
| SEQ read | 00:58.8 / 1.29 | 00:58.8 / 1.29 | 01:00.8 / 1.25 | 01:00.8 / 1.25 |
| REL create | 00:17.8 / 6.63 | 00:17.4 / 6.78 | 00:25.7 / 4.61 | 00:25.0 / 4.72 |
| Validate | 00:11.9 / 5.55 | 00:11.3 / 5.84 | 00:13.5 / 4.89 | 00:12.4 / 5.32 |
| Scratch files | 00:13.8 / 5 | 00:13.8 / 5 | 00:16.9 / 4.08 | 00:16.9 / 4.08 |
| Data transfer | 01:05.6 / 1.1 | 01:05.6 / 1.1 | 01:05.6 / 1.1 | 01:05.6 / 1.1 |
| **64'er-Faktor** | 2.6 | 2.7 | 2.3 | 2.3 |

### JiffyDOS C64 KERNAL, JiffyDOS 1581 ROM

| Operation | Unpatched | Directory only | Cylinder only | Combined |
|---|---:|---:|---:|---:|
| Format | 01:37.5 / 0.76 | 01:37.5 / 0.76 | 01:37.5 / 0.76 | 01:37.5 / 0.76 |
| Program SAVE | 00:27.4 / 5 | 00:27.4 / 5 | 00:28.5 / 4.81 | 00:28.5 / 4.81 |
| Program LOAD | 00:08.6 / 14.77 | 00:08.6 / 14.77 | 00:09.1 / 13.96 | 00:09.2 / 13.8 |
| SEQ write | 00:14.0 / 6.14 | 00:14.0 / 6.14 | 00:14.6 / 5.89 | 00:14.6 / 5.89 |
| SEQ read | 00:08.0 / 9.5 | 00:08.0 / 9.5 | 00:08.4 / 9.05 | 00:08.4 / 9.05 |
| REL create | 00:17.7 / 6.67 | 00:17.4 / 6.78 | 00:24.7 / 4.78 | 00:24.1 / 4.9 |
| Validate | 00:12.0 / 5.5 | 00:11.3 / 5.84 | 00:13.5 / 4.89 | 00:12.4 / 5.32 |
| Scratch files | 00:13.7 / 5.04 | 00:13.7 / 5.04 | 00:16.9 / 4.08 | 00:16.8 / 4.11 |
| Data transfer | 00:11.2 / 6.43 | 00:11.2 / 6.43 | 00:11.2 / 6.43 | 00:11.2 / 6.43 |
| **64'er-Faktor** | 6.9 | 7 | 6.4 | 6.4 |

**Reading the results.** Compare cache modes within a table to keep the
IEC protocol and host KERNAL fixed. For directory lookup after file reads
and immediate disk swaps, see the dedicated workloads above.

**Screen capture method.** Build all three cache modes for both drive ROMs.
Use the patched VICE binary, default PAL settings, true drive 8, the selected
C64 KERNAL and drive ROM, and a disposable copy of the blank image. The
benchmark formats the attached disk. At the C64 keyboard input loop
(`$E5CD`), load the PRG through the monitor and start its full-test entry
at `$0822`. At the RETURN prompt (`$083B`), place `$0D` at `$0277` and
set `$C6` to 1. Continue to the final RTS at `$0AC9`, after the score is
printed. Read `$0400–$07E7` as 25 rows of 40 mixed-case C64 screen codes.

Supply a local copy of the benchmark PRG and a disposable blank D81 to
repeat this test. The inputs used for these measurements had the following
SHA-256 hashes:

- `tests/fixtures/speed-test-fixed.prg`: `4356b3c3f97e88a6ccb56ddea7714725868abf1e93fa717779e5a8db437cffba`
- `tests/fixtures/speedempty.d81`: `b5b50fa6e17cd2d7fc8f2f714812b01353bfd60b630ba4753e1f092faac8db6d`

## Individual LOAD timings

Rows follow the actual access order. All timing columns are emulated C64 cycles.

### 32 × 512 B

| File | Stock | Cylinder | Directory | Combined |
|---|---:|---:|---:|---:|
| `F091` | 2,863,364 | 2,752,336 | 2,636,153 | 2,772,062 |
| `F130` | 2,025,088 | 2,198,656 | 1,488,116 | 2,179,945 |
| `F125` | 1,777,846 | 2,204,984 | 1,336,161 | 2,204,997 |
| `F121` | 1,770,537 | 2,211,170 | 1,092,130 | 2,210,337 |
| `F103` | 1,747,526 | 2,197,541 | 1,385,882 | 2,173,238 |
| `F017` | 1,637,077 | 2,069,693 | 1,332,158 | 1,554,415 |
| `F013` | 1,895,997 | 2,551,603 | 1,628,621 | 2,043,241 |
| `F088` | 1,715,776 | 2,148,067 | 1,368,058 | 2,127,127 |
| `F009` | 1,633,974 | 2,069,376 | 1,338,131 | 1,550,812 |
| `F019` | 1,678,893 | 2,110,216 | 1,379,906 | 1,615,975 |
| `F144` | 2,074,543 | 2,271,191 | 1,539,109 | 2,269,896 |
| `F015` | 1,736,074 | 2,170,575 | 1,444,479 | 1,659,525 |
| `F086` | 2,008,227 | 2,188,940 | 1,729,833 | 2,210,813 |
| `F035` | 1,746,223 | 2,161,934 | 1,405,476 | 1,617,853 |
| `F159` | 2,090,580 | 2,304,612 | 1,556,124 | 2,289,545 |
| `F038` | 1,769,135 | 2,204,035 | 1,475,295 | 1,687,679 |
| `F060` | 1,987,113 | 2,184,457 | 1,645,774 | 2,167,330 |
| `F071` | 1,748,007 | 2,201,540 | 1,469,004 | 2,200,384 |
| `F044` | 1,699,228 | 2,171,195 | 1,392,296 | 1,608,379 |
| `F074` | 1,769,003 | 2,187,425 | 1,429,708 | 2,190,732 |
| `F151` | 2,078,978 | 2,274,880 | 1,498,445 | 2,294,035 |
| `F068` | 1,785,285 | 2,238,858 | 1,433,355 | 2,236,334 |
| `F155` | 2,077,538 | 2,293,025 | 1,511,250 | 2,294,233 |
| `F025` | 1,736,366 | 2,186,901 | 1,438,720 | 1,654,001 |
| `F143` | 2,054,370 | 2,253,329 | 1,544,146 | 2,272,160 |
| `F016` | 1,721,914 | 2,136,989 | 1,461,934 | 1,660,236 |
| `F080` | 1,769,776 | 2,207,295 | 1,475,956 | 2,188,743 |
| `F077` | 1,782,240 | 2,234,608 | 1,501,976 | 2,194,089 |
| `F047` | 1,713,270 | 2,164,295 | 1,391,506 | 1,625,893 |
| `F046` | 1,705,196 | 2,119,750 | 1,342,420 | 1,105,228 |
| `F073` | 2,007,279 | 2,208,895 | 1,666,255 | 2,186,840 |
| `F010` | 1,687,715 | 2,132,962 | 1,406,921 | 1,622,974 |
| **Total cycles** | **59,494,138** | **71,011,333** | **47,745,298** | **63,669,051** |
| **Time factor vs. stock** | **1.000** | **1.194** | **0.803** | **1.070** |

Additional same-ID swap sequence (excluded from the total):

| File (disk) | Stock | Cylinder | Directory | Combined |
|---|---:|---:|---:|---:|
| `F159` (A) | 2,052,171 | 2,251,449 | 1,564,202 | 2,270,390 |
| `F003` (A) | 1,718,996 | 2,155,185 | 1,423,793 | 1,659,053 |
| `F003` (B) | 1,758,328 | 2,192,466 | 1,777,237 | 2,211,550 |
| `F156` (B) | 2,071,914 | 2,251,912 | 2,116,585 | 2,296,185 |
| `F156` (A) | 2,234,509 | 2,429,477 | 2,291,857 | 2,448,328 |
| `F158` (A) | 2,150,469 | 2,330,887 | 1,184,112 | 2,331,399 |
| `F158` (B) | 2,232,799 | 2,429,248 | 2,286,165 | 2,448,885 |
| `F000` (B) | 1,736,562 | 2,175,531 | 1,445,922 | 1,658,934 |
| `F000` (A) | 1,758,605 | 2,191,152 | 1,776,338 | 2,211,296 |
| `F159` (A) | 2,075,092 | 2,251,159 | 2,117,474 | 2,295,685 |
| **Total cycles** | **19,789,445** | **22,658,466** | **17,983,685** | **21,831,705** |
| **Time factor vs. stock** | **1.000** | **1.145** | **0.909** | **1.103** |

### 20 × 12 KiB

| File | Stock | Cylinder | Directory | Combined |
|---|---:|---:|---:|---:|
| `F124` | 25,834,040 | 26,723,407 | 25,656,284 | 26,763,527 |
| `F090` | 24,513,670 | 24,983,110 | 24,258,891 | 24,959,427 |
| `F040` | 24,371,705 | 25,591,001 | 23,959,081 | 24,943,971 |
| `F144` | 25,060,871 | 26,565,580 | 24,520,516 | 26,548,699 |
| `F072` | 24,504,013 | 26,507,193 | 24,250,915 | 26,501,183 |
| `F053` | 24,358,017 | 24,752,008 | 24,064,037 | 24,262,096 |
| `F065` | 24,647,713 | 26,839,937 | 23,897,656 | 26,875,421 |
| `F015` | 24,539,584 | 25,524,546 | 24,203,135 | 24,961,860 |
| `F140` | 24,748,515 | 26,526,732 | 24,233,096 | 26,525,654 |
| `F156` | 25,044,887 | 25,146,977 | 24,028,788 | 25,174,553 |
| `F005` | 24,453,542 | 26,432,372 | 24,197,805 | 25,937,221 |
| `F115` | 24,713,011 | 25,657,040 | 24,458,378 | 25,661,413 |
| `F106` | 24,571,314 | 26,593,237 | 24,329,929 | 26,567,516 |
| `F130` | 24,873,075 | 25,031,048 | 24,339,883 | 25,029,864 |
| `F039` | 24,461,194 | 26,500,820 | 24,196,337 | 26,011,552 |
| `F085` | 24,502,374 | 24,880,445 | 24,033,657 | 24,899,537 |
| `F019` | 24,383,778 | 25,596,140 | 24,054,240 | 25,033,209 |
| `F056` | 24,701,557 | 26,882,424 | 24,400,561 | 26,894,512 |
| `F030` | 24,647,040 | 26,028,889 | 24,323,342 | 25,486,223 |
| `F101` | 24,729,053 | 26,151,797 | 24,315,376 | 26,152,152 |
| **Total cycles** | **493,658,953** | **518,914,703** | **485,721,907** | **515,189,590** |
| **Time factor vs. stock** | **1.000** | **1.051** | **0.984** | **1.044** |

Additional same-ID swap sequence (excluded from the total):

| File (disk) | Stock | Cylinder | Directory | Combined |
|---|---:|---:|---:|---:|
| `F156` (A) | 24,918,191 | 25,098,836 | 24,071,380 | 25,099,012 |
| `F019` (A) | 24,483,873 | 25,692,519 | 24,185,988 | 25,199,774 |
| `F019` (B) | 24,631,453 | 25,591,688 | 24,637,425 | 25,639,333 |
| `F005` (B) | 24,292,788 | 26,242,442 | 24,000,634 | 25,769,314 |
| `F005` (A) | 24,325,556 | 25,478,207 | 24,381,410 | 25,539,826 |
| `F039` (A) | 24,322,881 | 25,507,967 | 24,350,823 | 25,516,969 |
| `F039` (B) | 24,695,247 | 25,649,543 | 24,709,709 | 25,683,332 |
| `F156` (B) | 24,803,837 | 25,815,592 | 24,863,138 | 25,825,721 |
| `F156` (A) | 25,088,956 | 26,057,928 | 25,149,119 | 26,074,285 |
| `F005` (A) | 24,487,194 | 26,449,512 | 24,166,584 | 25,976,175 |
| **Total cycles** | **246,049,976** | **257,584,234** | **244,516,210** | **256,323,741** |
| **Time factor vs. stock** | **1.000** | **1.047** | **0.994** | **1.042** |

### Turrican II, historical all-file shuffle

| File | Payload bytes | Stock | Cylinder | Directory | Combined |
|---|---:|---:|---:|---:|---:|
| `KT` | 16,225 | 32,807,027 | 33,859,847 | 32,754,171 | 33,900,344 |
| `AT` | 21,756 | 42,936,859 | 45,104,525 | 42,592,703 | 44,540,551 |
| `GT` | 15,641 | 30,877,068 | 32,305,948 | 30,484,128 | 31,666,784 |
| `BT` | 13,957 | 27,703,833 | 29,136,699 | 27,446,356 | 28,610,142 |
| `HT` | 20,374 | 39,925,284 | 41,954,282 | 39,535,547 | 41,296,316 |
| `CT` | 17,601 | 34,555,422 | 35,512,044 | 34,264,337 | 34,976,491 |
| `0T` | 11,904 | 23,556,209 | 24,732,974 | 23,190,016 | 24,198,422 |
| `TURRICAN II` | 18,034 | 35,207,380 | 36,941,671 | 34,877,118 | 36,401,263 |
| `TURRICAN 2 INTRO` | 36,905 | 71,509,787 | 74,803,284 | 71,230,771 | 74,287,822 |
| `DT` | 14,230 | 27,955,075 | 29,966,098 | 27,578,425 | 29,343,176 |
| `LT` | 20,708 | 40,779,496 | 41,928,503 | 40,324,211 | 41,269,459 |
| `TURRICAN 2 HIGH!` | 250 | 1,500,490 | 2,730,564 | 1,223,351 | 2,232,529 |
| `ET` | 18,904 | 37,389,428 | 38,523,309 | 36,967,758 | 37,856,172 |
| `FT` | 18,578 | 36,690,045 | 38,631,674 | 36,433,038 | 38,133,302 |
| `JT` | 14,497 | 28,790,856 | 29,777,858 | 28,282,481 | 29,030,837 |
| `IT` | 11,906 | 23,765,281 | 25,797,336 | 23,485,368 | 25,245,199 |
| **Total cycles** | — | **535,949,540** | **561,706,616** | **530,669,779** | **552,988,809** |
| **Time factor vs. stock** | — | **1.000** | **1.048** | **0.990** | **1.032** |

### Turrican II, startup followed by gameplay

| Phase | File | Payload bytes | Stock | Cylinder | Directory | Combined |
|---|---|---:|---:|---:|---:|---:|
| Startup | `TURRICAN II` | 18,034 | 35,649,056 | 36,604,557 | 35,688,461 | 36,647,626 |
| Startup | `TURRICAN 2 INTRO` | 36,905 | 71,627,497 | 74,868,980 | 71,353,119 | 74,357,363 |
| Gameplay | `IT` | 11,906 | 23,597,976 | 25,545,064 | 23,324,105 | 25,091,767 |
| Gameplay | `CT` | 17,601 | 34,489,108 | 35,474,605 | 34,065,428 | 34,812,593 |
| Gameplay | `LT` | 20,708 | 40,666,379 | 42,634,295 | 40,387,809 | 42,139,648 |
| Gameplay | `DT` | 14,230 | 28,068,013 | 30,004,062 | 27,612,801 | 29,375,981 |
| Gameplay | `KT` | 16,225 | 32,271,853 | 33,420,556 | 32,038,698 | 32,984,277 |
| Gameplay | `BT` | 13,957 | 27,715,392 | 29,158,327 | 27,498,090 | 28,701,565 |
| Gameplay | `0T` | 11,904 | 23,471,812 | 23,890,142 | 23,212,085 | 23,376,438 |
| Gameplay | `AT` | 21,756 | 42,788,503 | 45,776,751 | 42,125,847 | 44,722,189 |
| Gameplay | `FT` | 18,578 | 36,705,213 | 37,868,791 | 36,428,917 | 37,376,856 |
| Gameplay | `TURRICAN 2 HIGH!` | 250 | 1,449,645 | 1,883,459 | 1,176,010 | 1,384,864 |
| Gameplay | `GT` | 15,641 | 31,067,919 | 32,462,470 | 30,588,949 | 31,783,307 |
| Gameplay | `HT` | 20,374 | 40,121,116 | 42,043,278 | 39,819,499 | 41,558,497 |
| Gameplay | `ET` | 18,904 | 37,305,472 | 38,463,927 | 37,040,739 | 37,971,842 |
| Gameplay | `JT` | 14,497 | 28,815,994 | 30,570,467 | 28,525,632 | 30,093,907 |
| **Startup subtotal (cycles)** | — | — | **107,276,553** | **111,473,537** | **107,041,580** | **111,004,989** |
| **Startup factor vs. stock** | — | — | **1.000** | **1.039** | **0.998** | **1.035** |
| **Gameplay subtotal (cycles)** | — | — | **428,534,395** | **449,196,194** | **423,844,609** | **441,373,731** |
| **Gameplay factor vs. stock** | — | — | **1.000** | **1.048** | **0.989** | **1.030** |
| **Total cycles** | — | — | **535,810,948** | **560,669,731** | **530,886,189** | **552,378,720** |
| **Time factor vs. stock** | — | — | **1.000** | **1.046** | **0.991** | **1.031** |
