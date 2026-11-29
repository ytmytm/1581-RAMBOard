# Commodore 1581 RAM expansion: VICE performance tests

The directory-only ROM gave the shortest total time in the shuffled workloads. Relative to stock, it reduced LOAD time by **19.75% for 512-byte files**, **1.62% for 12 KiB files**, and **1.11% for Turrican II after startup**. Its largest gain was a 79.15% reduction when looking up the last one-byte file in a 160-entry directory for the second time. Its first directory LOAD on the small test disk took 2.74% longer than stock.

## Setup and units

All four configurations used a PAL C64 with the stock KERNAL, true 1581 drive emulation, and 8 KiB of expansion RAM at `$2000–$3FFF`. The patched VICE build is based on `157e7449f59c871687838986c3979f5abccd2b68`. The monitor stopwatch counted emulated C64 cycles around each KERNAL LOAD, including IEC transfer. Each ROM started a workload fresh and retained drive state between LOADs. Lower cycle counts are faster. Percentages give the change in elapsed time relative to stock for the same workload.

| ROM label | Drive behavior |
|---|---|
| Stock | Commodore 318045-02; standard one-side track buffer |
| Cylinder | Original full-cylinder patch at `9707692`; reads both sides on a miss |
| Directory | Standard track buffer plus 31 directory-track sector slots |
| Combined | Full-cylinder cache plus 11 directory-track sector slots |

The comparison tables below record the firmware before the logical-write optimization. The final section gives the updated measurements.

## Directory and file operations

The first three rows are consecutive operations on a D81 with one 16 KiB file. The fourth times a second LOAD of the last one-byte file on a 160-entry image. The cylinder-only measurements for the first three rows repeated identically in three runs. A dash denotes a configuration that was not measured for that operation.

| Operation | Stock cycles | Cylinder cycles | Directory cycles | Combined cycles |
|---|---:|---:|---:|---:|
| First directory | 993,987 | 1,210,817 | 1,021,268 | 1,217,992 |
| 16 KiB PRG | 31,800,795 | 32,548,462 | 31,793,674 | 32,537,002 |
| Directory after PRG | 535,884 | 1,541,744 | 220,478 | 220,436 |
| Second LOAD of file 160 | 1,090,650 | — | 227,443 | 1,250,604 |

On the second listing of the small directory, both directory-cache variants reduced elapsed time by about 59%. On the last-file lookup the combined ROM took 14.67% longer than stock.

A separate compatibility run used the directory-only patch on a JiffyDOS **drive** ROM with the stock C64 KERNAL. It recorded **1,020,891**, **31,793,017**, **220,150**, and **227,915** cycles in the row order above. No unpatched JiffyDOS baseline was measured in that run.

## Shuffled file access

Every ROM used the same file order within each workload (random seed 1581). The totals include only the timed file LOADs.

| Workload | Stock cycles | Cylinder cycles (change) | Directory cycles (change) | Combined cycles (change) |
|---|---:|---:|---:|---:|
| 32 × 512 B | 59,494,138 | 71,011,333 (+19.36%) | 47,744,816 (-19.75%) | 63,670,030 (+7.02%) |
| 20 × 12 KiB | 493,658,953 | 518,914,703 (+5.12%) | 485,684,256 (-1.62%) | 515,188,427 (+4.36%) |
| Turrican II, historical all-file shuffle | 535,949,540 | 561,706,616 (+4.81%) | 530,671,288 (-0.98%) | 552,986,083 (+3.18%) |

- **Short synthetic files.** The 32 files were sampled without replacement from 160 entries. Their entries occupied 16 directory sectors. Each file occupied three blocks.
- **Long synthetic files.** One file was chosen from each of 20 distinct directory sectors (T40/S3–S22). Entry 20 (`F019`) was in T40/S5 and entry 40 (`F039`) in T40/S7 on disk A. Each measured PRG had 12 KiB of payload in 49 linked blocks, used both sides, and crossed at least one cylinder boundary. The test checked these properties on both images.
- **Historical Turrican II all-file shuffle.** All 16 PRGs on the original image were loaded once, totaling 271,470 payload bytes. Their entries occupied T40/S3–S5. For the 250-byte high-score file the directory-only ROM saved 18.45%; for the 36,905-byte intro it saved 0.39%. These are ordinary KERNAL LOADs measured on a copy of the game disk. Gameplay and any custom loader were outside the benchmark.

### Turrican II after startup

Each ROM boots with the disk attached. The test first loads `TURRICAN II` and
`TURRICAN 2 INTRO` once, in directory order. These 54,939 bytes are reported
as startup cost. The next 14 LOADs cover the remaining 216,531 bytes once
each in a seeded shuffle. Drive and cache state carry over from startup.
The gameplay column measures KERNAL file I/O under this access pattern.

| ROM | Startup: 2 LOADs (cycles) | Gameplay: 14 LOADs (cycles) | Gameplay time vs. stock |
|---|---:|---:|---:|
| Stock 318045-02 | 107,276,553 | 428,534,395 | baseline |
| Both sides only | 111,473,537 | 449,196,194 | +4.82% |
| Directory only | 107,051,898 | 423,784,321 | -1.11% |
| Both sides + directory | 111,011,147 | 441,255,474 | +2.97% |

## Correctness and media changes

The directory benchmark checked the loaded 16 KiB byte for byte, directory contents, SAVE/readback, SCRATCH, an immediate same-ID media change, partition creation and formatting, return to the root, initialization, drive reset, and errors for a missing file and an empty drive.

Each synthetic shuffled run continued with ten additional LOADs covering warm-up and four immediate swaps (A→B→A→B→A). Both disks used ID 81 and matching names and sizes, with different contents and half the names exchanged in adjacent pairs. The first LOAD after each swap repeated the last filename. All **168 short-file payloads** and **120 long-file payloads** matched the expected disk and file across the four ROMs. All 64 game payloads and their KERNAL end addresses were verified in each of the two Turrican II experiments. The swap probes are excluded from the performance totals.

## Reproducing the measurements

Run from the project root with the patched VICE build and KickAssembler available:

| Workload | Command or historical revision |
|---|---|
| Directory, 16 KiB file and last-file lookup | `tests/read-bench.sh`; the original cylinder-only comparison is at `9707692` |
| Shuffled 512-byte files | `python3 tests/random-read.py` at `19fdd01` |
| Shuffled 12 KiB files | `python3 tests/random-read.py` |
| Turrican II, startup followed by gameplay | `python3 tests/random-read.py --game-image Turrican_2_1992_Rainbow_Arts.d81` |

The historical all-file shuffle used the same command at revision `6a30f1d`.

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
| Program SAVE | 01:10.3 / 1.95 | 01:10.3 / 1.95 | 01:11.3 / 1.92 | 01:11.5 / 1.92 |
| Program LOAD | 01:40.9 / 1.26 | 01:40.8 / 1.26 | 01:45.4 / 1.2 | 01:45.4 / 1.2 |
| SEQ write | 00:39.4 / 2.18 | 00:39.4 / 2.18 | 00:40.1 / 2.14 | 00:40.2 / 2.14 |
| SEQ read | 00:58.9 / 1.29 | 00:58.9 / 1.29 | 01:00.9 / 1.25 | 01:00.9 / 1.25 |
| REL create | 00:17.8 / 6.63 | 00:17.5 / 6.74 | 00:25.8 / 4.59 | 00:25.1 / 4.7 |
| Validate | 00:11.9 / 5.55 | 00:11.3 / 5.84 | 00:13.5 / 4.89 | 00:12.4 / 5.32 |
| Scratch files | 00:13.8 / 5 | 00:13.8 / 5 | 00:16.9 / 4.08 | 00:16.9 / 4.08 |
| Data transfer | 01:05.0 / 1.11 | 01:05.0 / 1.11 | 01:05.0 / 1.11 | 01:05.0 / 1.11 |
| **64'er-Faktor** | 2.7 | 2.8 | 2.4 | 2.4 |

### Commodore C64 KERNAL, JiffyDOS 1581 ROM

| Operation | Unpatched | Directory only | Cylinder only | Combined |
|---|---:|---:|---:|---:|
| Format | 01:37.5 / 0.76 | 01:37.5 / 0.76 | 01:37.5 / 0.76 | 01:37.5 / 0.76 |
| Program SAVE | 01:10.3 / 1.95 | 01:10.3 / 1.95 | 01:11.4 / 1.92 | 01:11.4 / 1.92 |
| Program LOAD | 01:40.9 / 1.26 | 01:40.9 / 1.26 | 01:45.4 / 1.2 | 01:45.3 / 1.21 |
| SEQ write | 00:39.4 / 2.18 | 00:39.5 / 2.18 | 00:40.2 / 2.14 | 00:40.2 / 2.14 |
| SEQ read | 00:58.9 / 1.29 | 00:58.9 / 1.29 | 01:00.9 / 1.25 | 01:00.9 / 1.25 |
| REL create | 00:17.8 / 6.63 | 00:17.5 / 6.74 | 00:25.7 / 4.61 | 00:25.0 / 4.72 |
| Validate | 00:11.9 / 5.55 | 00:11.3 / 5.84 | 00:13.5 / 4.89 | 00:12.4 / 5.32 |
| Scratch files | 00:13.8 / 5 | 00:13.7 / 5.04 | 00:16.9 / 4.08 | 00:16.9 / 4.08 |
| Data transfer | 01:05.0 / 1.11 | 01:05.1 / 1.11 | 01:05.0 / 1.11 | 01:05.0 / 1.11 |
| **64'er-Faktor** | 2.7 | 2.8 | 2.4 | 2.4 |

### JiffyDOS C64 KERNAL, Commodore 1581 ROM

| Operation | Unpatched | Directory only | Cylinder only | Combined |
|---|---:|---:|---:|---:|
| Format | 01:37.5 / 0.76 | 01:37.5 / 0.76 | 01:37.5 / 0.76 | 01:37.5 / 0.76 |
| Program SAVE | 01:25.2 / 1.61 | 01:25.2 / 1.61 | 01:26.3 / 1.59 | 01:26.3 / 1.59 |
| Program LOAD | 01:41.0 / 1.26 | 01:41.0 / 1.26 | 01:45.6 / 1.2 | 01:45.6 / 1.2 |
| SEQ write | 00:48.2 / 1.78 | 00:48.2 / 1.78 | 00:49.0 / 1.76 | 00:49.0 / 1.76 |
| SEQ read | 00:58.8 / 1.29 | 00:58.8 / 1.29 | 01:00.8 / 1.25 | 01:00.7 / 1.25 |
| REL create | 00:17.8 / 6.63 | 00:17.4 / 6.78 | 00:25.7 / 4.61 | 00:25.1 / 4.7 |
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
| SEQ write | 00:14.0 / 6.14 | 00:13.9 / 6.19 | 00:14.6 / 5.89 | 00:14.6 / 5.89 |
| SEQ read | 00:08.0 / 9.5 | 00:08.0 / 9.5 | 00:08.4 / 9.05 | 00:08.4 / 9.05 |
| REL create | 00:17.7 / 6.67 | 00:17.5 / 6.74 | 00:24.7 / 4.78 | 00:24.2 / 4.88 |
| Validate | 00:12.0 / 5.5 | 00:11.4 / 5.79 | 00:13.5 / 4.89 | 00:12.4 / 5.32 |
| Scratch files | 00:13.7 / 5.04 | 00:13.8 / 5 | 00:16.9 / 4.08 | 00:16.9 / 4.08 |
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

Local benchmark inputs (SHA-256):

- `speed-test-fixed.prg`: `4356b3c3f97e88a6ccb56ddea7714725868abf1e93fa717779e5a8db437cffba`
- `speedempty.d81`: `b5b50fa6e17cd2d7fc8f2f714812b01353bfd60b630ba4753e1f092faac8db6d`

## Individual LOAD timings

Rows follow the actual access order. All timing columns are emulated C64 cycles.

### 32 × 512 B

| File | Stock | Cylinder | Directory | Combined |
|---|---:|---:|---:|---:|
| `F091` | 2,863,364 | 2,752,336 | 2,636,207 | 2,772,358 |
| `F130` | 2,025,088 | 2,198,656 | 1,488,389 | 2,179,946 |
| `F125` | 1,777,846 | 2,204,984 | 1,335,485 | 2,204,700 |
| `F121` | 1,770,537 | 2,211,170 | 1,092,630 | 2,210,337 |
| `F103` | 1,747,526 | 2,197,541 | 1,385,275 | 2,173,367 |
| `F017` | 1,637,077 | 2,069,693 | 1,331,848 | 1,554,286 |
| `F013` | 1,895,997 | 2,551,603 | 1,629,307 | 2,043,241 |
| `F088` | 1,715,776 | 2,148,067 | 1,369,030 | 2,127,127 |
| `F009` | 1,633,974 | 2,069,376 | 1,337,855 | 1,550,812 |
| `F019` | 1,678,893 | 2,110,216 | 1,379,033 | 1,616,499 |
| `F144` | 2,074,543 | 2,271,191 | 1,541,125 | 2,269,009 |
| `F015` | 1,736,074 | 2,170,575 | 1,442,720 | 1,659,887 |
| `F086` | 2,008,227 | 2,188,940 | 1,729,833 | 2,210,206 |
| `F035` | 1,746,223 | 2,161,934 | 1,405,476 | 1,618,169 |
| `F159` | 2,090,580 | 2,304,612 | 1,556,263 | 2,289,492 |
| `F038` | 1,769,135 | 2,204,035 | 1,475,164 | 1,688,701 |
| `F060` | 1,987,113 | 2,184,457 | 1,646,524 | 2,166,225 |
| `F071` | 1,748,007 | 2,201,540 | 1,468,587 | 2,202,251 |
| `F044` | 1,699,228 | 2,171,195 | 1,391,803 | 1,606,332 |
| `F074` | 1,769,003 | 2,187,425 | 1,430,015 | 2,191,341 |
| `F151` | 2,078,978 | 2,274,880 | 1,497,264 | 2,294,034 |
| `F068` | 1,785,285 | 2,238,858 | 1,434,999 | 2,236,334 |
| `F155` | 2,077,538 | 2,293,025 | 1,511,268 | 2,295,092 |
| `F025` | 1,736,366 | 2,186,901 | 1,437,096 | 1,654,632 |
| `F143` | 2,054,370 | 2,253,329 | 1,545,159 | 2,270,707 |
| `F016` | 1,721,914 | 2,136,989 | 1,462,679 | 1,660,199 |
| `F080` | 1,769,776 | 2,207,295 | 1,477,239 | 2,188,743 |
| `F077` | 1,782,240 | 2,234,608 | 1,500,320 | 2,193,485 |
| `F047` | 1,713,270 | 2,164,295 | 1,391,581 | 1,626,528 |
| `F046` | 1,705,196 | 2,119,750 | 1,342,050 | 1,106,592 |
| `F073` | 2,007,279 | 2,208,895 | 1,665,693 | 2,183,886 |
| `F010` | 1,687,715 | 2,132,962 | 1,406,899 | 1,625,512 |

Additional same-ID swap sequence (excluded from the total):

| File (disk) | Stock | Cylinder | Directory | Combined |
|---|---:|---:|---:|---:|
| `F159` (A) | 2,052,171 | 2,251,449 | 1,563,354 | 2,270,391 |
| `F003` (A) | 1,718,996 | 2,155,185 | 1,424,147 | 1,659,752 |
| `F003` (B) | 1,758,328 | 2,192,466 | 1,778,688 | 2,212,139 |
| `F156` (B) | 2,071,914 | 2,251,912 | 2,115,955 | 2,292,329 |
| `F156` (A) | 2,234,509 | 2,429,477 | 2,292,309 | 2,450,943 |
| `F158` (A) | 2,150,469 | 2,330,887 | 1,184,914 | 2,329,797 |
| `F158` (B) | 2,232,799 | 2,429,248 | 2,285,066 | 2,447,872 |
| `F000` (B) | 1,736,562 | 2,175,531 | 1,445,922 | 1,660,062 |
| `F000` (A) | 1,758,605 | 2,191,152 | 1,776,338 | 2,212,078 |
| `F159` (A) | 2,075,092 | 2,251,159 | 2,117,474 | 2,294,904 |

### 20 × 12 KiB

| File | Stock | Cylinder | Directory | Combined |
|---|---:|---:|---:|---:|
| `F124` | 25,834,040 | 26,723,407 | 25,654,708 | 26,763,527 |
| `F090` | 24,513,670 | 24,983,110 | 24,258,301 | 24,958,014 |
| `F040` | 24,371,705 | 25,591,001 | 23,962,184 | 24,949,169 |
| `F144` | 25,060,871 | 26,565,580 | 24,516,737 | 26,547,726 |
| `F072` | 24,504,013 | 26,507,193 | 24,230,848 | 26,500,905 |
| `F053` | 24,358,017 | 24,752,008 | 24,084,562 | 24,277,061 |
| `F065` | 24,647,713 | 26,839,937 | 23,880,335 | 26,858,702 |
| `F015` | 24,539,584 | 25,524,546 | 24,221,498 | 24,961,080 |
| `F140` | 24,748,515 | 26,526,732 | 24,208,334 | 26,505,090 |
| `F156` | 25,044,887 | 25,146,977 | 23,997,006 | 25,175,364 |
| `F005` | 24,453,542 | 26,432,372 | 24,199,202 | 25,938,022 |
| `F115` | 24,713,011 | 25,657,040 | 24,452,386 | 25,679,923 |
| `F106` | 24,571,314 | 26,593,237 | 24,314,530 | 26,566,931 |
| `F130` | 24,873,075 | 25,031,048 | 24,336,332 | 25,030,990 |
| `F039` | 24,461,194 | 26,500,820 | 24,195,043 | 26,007,829 |
| `F085` | 24,502,374 | 24,880,445 | 24,035,304 | 24,901,694 |
| `F019` | 24,383,778 | 25,596,140 | 24,058,475 | 25,034,561 |
| `F056` | 24,701,557 | 26,882,424 | 24,420,765 | 26,897,605 |
| `F030` | 24,647,040 | 26,028,889 | 24,342,923 | 25,501,400 |
| `F101` | 24,729,053 | 26,151,797 | 24,314,783 | 26,132,834 |

Additional same-ID swap sequence (excluded from the total):

| File (disk) | Stock | Cylinder | Directory | Combined |
|---|---:|---:|---:|---:|
| `F156` (A) | 24,918,191 | 25,098,836 | 24,091,720 | 25,098,981 |
| `F019` (A) | 24,483,873 | 25,692,519 | 24,206,027 | 25,203,718 |
| `F019` (B) | 24,631,453 | 25,591,688 | 24,634,171 | 25,630,128 |
| `F005` (B) | 24,292,788 | 26,242,442 | 24,001,256 | 25,734,967 |
| `F005` (A) | 24,325,556 | 25,478,207 | 24,381,244 | 25,522,082 |
| `F039` (A) | 24,322,881 | 25,507,967 | 24,353,167 | 25,478,295 |
| `F039` (B) | 24,695,247 | 25,649,543 | 24,707,508 | 25,686,333 |
| `F156` (B) | 24,803,837 | 25,815,592 | 24,863,065 | 25,820,421 |
| `F156` (A) | 25,088,956 | 26,057,928 | 25,167,795 | 26,076,846 |
| `F005` (A) | 24,487,194 | 26,449,512 | 24,169,162 | 25,977,937 |

### Turrican II, historical all-file shuffle

| File | Payload bytes | Stock | Cylinder | Directory | Combined |
|---|---:|---:|---:|---:|---:|
| `KT` | 16,225 | 32,807,027 | 33,859,847 | 32,754,044 | 33,879,109 |
| `AT` | 21,756 | 42,936,859 | 45,104,525 | 42,572,469 | 44,545,242 |
| `GT` | 15,641 | 30,877,068 | 32,305,948 | 30,463,382 | 31,664,029 |
| `BT` | 13,957 | 27,703,833 | 29,136,699 | 27,465,852 | 28,629,822 |
| `HT` | 20,374 | 39,925,284 | 41,954,282 | 39,499,823 | 41,252,483 |
| `CT` | 17,601 | 34,555,422 | 35,512,044 | 34,240,192 | 34,999,520 |
| `0T` | 11,904 | 23,556,209 | 24,732,974 | 23,213,998 | 24,194,469 |
| `TURRICAN II` | 18,034 | 35,207,380 | 36,941,671 | 34,937,126 | 36,429,467 |
| `TURRICAN 2 INTRO` | 36,905 | 71,509,787 | 74,803,284 | 71,228,603 | 74,283,305 |
| `DT` | 14,230 | 27,955,075 | 29,966,098 | 27,579,599 | 29,341,756 |
| `LT` | 20,708 | 40,779,496 | 41,928,503 | 40,322,105 | 41,254,432 |
| `TURRICAN 2 HIGH!` | 250 | 1,500,490 | 2,730,564 | 1,223,626 | 2,230,855 |
| `ET` | 18,904 | 37,389,428 | 38,523,309 | 36,949,418 | 37,875,017 |
| `FT` | 18,578 | 36,690,045 | 38,631,674 | 36,433,508 | 38,133,123 |
| `JT` | 14,497 | 28,790,856 | 29,777,858 | 28,297,624 | 29,032,679 |
| `IT` | 11,906 | 23,765,281 | 25,797,336 | 23,489,919 | 25,240,775 |

### Turrican II, startup followed by gameplay

| Phase | File | Payload bytes | Stock | Cylinder | Directory | Combined |
|---|---|---:|---:|---:|---:|---:|
| Startup | `TURRICAN II` | 18,034 | 35,649,056 | 36,604,557 | 35,680,454 | 36,644,931 |
| Startup | `TURRICAN 2 INTRO` | 36,905 | 71,627,497 | 74,868,980 | 71,371,444 | 74,366,216 |
| Gameplay | `IT` | 11,906 | 23,597,976 | 25,545,064 | 23,322,159 | 25,085,693 |
| Gameplay | `CT` | 17,601 | 34,489,108 | 35,474,605 | 34,047,426 | 34,812,731 |
| Gameplay | `LT` | 20,708 | 40,666,379 | 42,634,295 | 40,392,888 | 42,138,888 |
| Gameplay | `DT` | 14,230 | 28,068,013 | 30,004,062 | 27,611,905 | 29,379,120 |
| Gameplay | `KT` | 16,225 | 32,271,853 | 33,420,556 | 32,055,706 | 32,981,816 |
| Gameplay | `BT` | 13,957 | 27,715,392 | 29,158,327 | 27,496,506 | 28,682,385 |
| Gameplay | `0T` | 11,904 | 23,471,812 | 23,890,142 | 23,212,742 | 23,372,757 |
| Gameplay | `AT` | 21,756 | 42,788,503 | 45,776,751 | 42,144,204 | 44,699,717 |
| Gameplay | `FT` | 18,578 | 36,705,213 | 37,868,791 | 36,414,137 | 37,358,962 |
| Gameplay | `TURRICAN 2 HIGH!` | 250 | 1,449,645 | 1,883,459 | 1,152,440 | 1,370,189 |
| Gameplay | `GT` | 15,641 | 31,067,919 | 32,462,470 | 30,586,911 | 31,762,211 |
| Gameplay | `HT` | 20,374 | 40,121,116 | 42,043,278 | 39,841,912 | 41,545,210 |
| Gameplay | `ET` | 18,904 | 37,305,472 | 38,463,927 | 36,998,593 | 37,972,733 |
| Gameplay | `JT` | 14,497 | 28,815,994 | 30,570,467 | 28,506,792 | 30,093,062 |

## Profiling logical writes

A diagnostic build of the directory-only Commodore ROM at `ac064cc` counted controller job scans, cache hits, fills and invalidations in drive RAM. On the one-file disk, SAVE scanned logical WRITE (`$90`) **11 times** and SCRATCH scanned it **5 times**. Each scan discarded all 31 tags. The warm directory listing had two hits and no fills. The 16 KiB file LOAD scanned 72 logical READ jobs and performed no invalidations. These counters measure scanner visits, including retries. All elapsed times below come from separate runs with the counters removed.

The revised ROM discards only the slot indexed by the logical sector on a normal WRITE. A write on another track with the same sector number can evict that slot too. Disk changes and special jobs that previously cleared all slots still do so. Directory-only and combined builds use this path.

| Directory-only workload | Before (cycles) | Selective invalidation (cycles) | Elapsed change |
|---|---:|---:|---:|
| Cold directory | 1,021,268 | 1,020,938 | -0.032% |
| 16 KiB PRG | 31,793,674 | 31,773,963 | -0.062% |
| Directory after PRG | 220,478 | 220,332 | -0.066% |
| Second LOAD of file 160 | 227,443 | 227,671 | +0.100% |
| Large directory after SAVE | 10,956,133 | 10,925,228 | -0.282% |
| Large directory after SCRATCH | 10,687,961 | 10,154,846 | -4.988% |
| 32 × 512 B, shuffled | 47,744,816 | 47,745,298 | +0.001% |
| 20 × 12 KiB, shuffled | 485,684,256 | 485,721,907 | +0.008% |
| Turrican II startup | 107,051,898 | 107,041,580 | -0.010% |
| Turrican II gameplay | 423,784,321 | 423,844,609 | +0.014% |

The largest repeatable benefit was listing the 160-file disk after SCRATCH. After two LOADs of file 160, `make test` saves NEW, lists the directory, scratches NEW and lists it again. Both listings are compared byte for byte with Commodore DOS on independent copies of the image. The four same-ID swaps in each shuffled synthetic workload also returned the expected payloads. Elapsed times include IEC transfer and rotational waits.

The same regression sequence passed with both patched Commodore DOS and private JiffyDOS drive ROMs using the stock C64 KERNAL. The table gives the six monitor readings for each build.

| Operation | Commodore directory | Commodore combined | JiffyDOS directory | JiffyDOS combined |
|---|---:|---:|---:|---:|
| Cold directory | 1,020,938 | 1,217,898 | 1,020,487 | 1,217,959 |
| 16 KiB PRG | 31,773,963 | 32,536,900 | 31,795,705 | 32,534,768 |
| Directory after PRG | 220,332 | 219,980 | 220,123 | 219,494 |
| Second LOAD of file 160 | 227,671 | 1,250,461 | 227,975 | 1,274,625 |
| Large directory after SAVE | 10,925,228 | 11,938,486 | 10,945,842 | 11,938,470 |
| Large directory after SCRATCH | 10,154,846 | 11,881,463 | 10,166,646 | 11,881,406 |

Two other prototypes retained full invalidation. One deferred clearing tags until the next fill. The other used five indexed stores per loop iteration. The following exploratory run used a fresh one-file image per build and timed a consecutive sequence of DOS operations. The monitor also inspected expansion RAM between operations, so use the rows for within-run comparisons.

| One-file disk (cycles) | Before | Deferred clear | Unrolled clear | Selective invalidation |
|---|---:|---:|---:|---:|
| First directory | 1,021,268 | 1,001,219 | 1,001,581 | 1,014,585 |
| 16 KiB PRG | 31,793,674 | 31,795,804 | 31,794,351 | 31,773,332 |
| Warm directory | 220,478 | 219,482 | 220,142 | 219,795 |
| SAVE NEW | 2,206,416 | 2,205,605 | 2,206,312 | 2,205,386 |
| Directory after SAVE | 285,498 | 285,068 | 285,428 | 285,647 |
| SCRATCH NEW | 1,150,196 | 1,131,338 | 1,130,894 | 1,130,762 |
| Directory after SCRATCH | 221,125 | 221,410 | 221,999 | 220,260 |

On a fresh 160-file disk, the same sequence loaded F159 in place of the 16 KiB PRG.

| 160-file disk (cycles) | Before | Deferred clear | Selective invalidation |
|---|---:|---:|---:|
| First directory | 11,303,991 | 11,292,470 | 11,305,198 |
| LOAD F159 | 1,250,188 | 1,261,708 | 1,248,950 |
| Warm directory | 10,086,316 | 10,088,182 | 10,084,570 |
| SAVE NEW | 3,882,505 | 3,880,145 | 3,883,947 |
| Directory after SAVE | 10,918,751 | 10,916,960 | 10,885,617 |
| SCRATCH NEW | 2,027,511 | 2,029,784 | 2,017,998 |
| Directory after SCRATCH | 10,631,927 | 10,631,331 | 10,103,530 |

The deferred-clear prototype used 47,706,882 cycles for the short shuffle, 485,836,112 for the long shuffle, and 107,059,991 / 423,868,957 for Turrican II startup / gameplay. The measurements favor keeping unaffected directory entries across writes. Read-only workloads show little change.
