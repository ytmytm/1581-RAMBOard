# Commodore 1581 FAT12 User Manual

Use a 3½-inch double-density (DD) 720 KiB floppy to exchange files between
your Commodore 64 or 128 and a PC. Once you select PC mode, the drive handles
FAT12 and you can use the usual Commodore BASIC commands.

**Start with a copy of your disk.** Write support is experimental. The ROM
has been tested in VICE with true drive emulation, including JiffyDOS
6.01 on the C64 and C128. Physical drives still need testing.

With JiffyDOS on both the C64 and the 1581, the fast loader does not
check RUN/STOP during transfer. Let the transfer finish. With a standard
C64 KERNAL or native C128 burst LOAD you can interrupt and retry.
If JiffyDOS reports `?LOAD ERROR`, discard the partial load. Machine-code
loaders should also check READST for errors even when carry is clear.

## 1. Getting started

You need a 1581 with a FAT12-enabled ROM. The 8 KiB version runs on an
unexpanded drive. The 16 KiB version requires a RAMBOard. Both offer the
same commands. The ROM does not detect the expansion automatically.
See [Choosing a ROM](#choosing-a-rom) if you need to build one.

The examples use **device 8**. If your drive has a different device
number, substitute it in `open`, `load` and `save`. Channel 15 is the
drive's command and status channel.

1. Insert a PC-formatted 720 KiB FAT12 disk. A 1.44 MB HD disk or a D81
   image uses a different format.
2. Press **SHIFT+C=** on the C64 to select the mixed-case character set.
   Skip this step if you can already see lowercase letters.
3. Enter each of the following lines and press RETURN.

```basic
open15,8,15,"u0>m2":close15
load"$",8
list
```

The character after `u` is **zero**. Type the commands and mode letters
without SHIFT. In the default character set the same keystrokes display
`OPEN15,8,15,"U0>M2":CLOSE15`. The drive leaves the choice of character
set to you.

**Save your BASIC program before loading a directory.** On the C64,
`load"$",8` replaces the program in memory with the directory listing.

### Returning to Commodore disks

Close all data files and **insert a Commodore 1581 disk before switching
back**. Both mode commands automatically initialize the selected file
system, just like sending `i` in that mode. With the wrong disk inserted,
initialization can report an error even though the mode has changed.

```basic
open15,8,15,"u0>m0":close15
```

The drive starts in CBM DOS after power-on or a drive reset. Closing
channel 15 leaves PC mode active. When you insert another PC disk, use
`u0>m2` again to check both copies of the FAT and return to the root
directory.

## 2. Reading a directory

Here is a listing from a disk created on a PC.

```text
0 "LINUX TEST1     " pc 12
1   "HELLO.PRG"        prg
1   "LOG.SEQ"          seq
1   "NOTES.TXT"        seq
1   "Long File 01.prg" prg
1   "ABCDEFGHIJKLMN#1" seq
1   "ABCDEFGHIJKLMN#2" seq
0   "GAMES"            dir
0   "My Documents"     dir
0   "ABCDEFGHIJKLMN#3" dir
699 blocks free.
```

- The reverse-video heading shows the volume label at the root and the
  current directory name in a subdirectory. A disk without a label shows
  `PC FAT12` at the root.
- **One block is 1024 bytes** on these disks. This is one FAT cluster,
  made up of two 512-byte sectors. A 1025-byte file uses two blocks.
  An empty file uses zero.
- Directories appear as `dir` with a size of zero. The clusters used by
  subdirectories still reduce the free space on the disk.
- `699 blocks free.` means 699 × 1024 = 715,776 bytes available. A freshly
  formatted disk has 713 free clusters.
- The drive displays `prg` for .PRG, `usr` for .USR and `seq` for all
  other files. These are hints based on the filename extension.
- A trailing `<`, as in `prg<`, marks the FAT read-only attribute.
  You can read a locked file. Replacing, updating, renaming or deleting
  it returns error 26. Clear the attribute on a PC to unlock the file.
  Hidden and system files remain visible. The drive preserves existing
  file attributes and creates ordinary files with all attribute bits clear.
  There is no Commodore splat (`*`) marker for incomplete files.

### Filenames and letter case

Include the extension when entering a filename. The drive preserves
capitalization and ignores ASCII letter case during lookup. For example,
you can open `MixEd.Bin` as `mixed.bin`. If you see graphics in place of
letters, press SHIFT+C=.

The drive converts filenames between PETSCII and ASCII. **File contents
pass through unchanged.** Programs and binary data retain every byte.
Text files may need separate character and line-ending conversion.
BASIC's `print#` adds a carriage return unless you end the statement with
a semicolon.

A new name can contain up to **16 characters including the dot and
extension**. Use English letters, digits, internal spaces, dots and
hyphens. Avoid commas, colons, equals signs and wildcards. In a
16-character name, positions 14 and 15 are reserved for the drive's use
of `#`. Other characters are allowed in those positions.

The full PC name stays on disk when the drive displays a shorter name.

| PC name | Example C64 name |
|---|---|
| `Long File 01.prg` | `Long File 01.prg` |
| `ABCDEFGHIJKLMNOP-one.txt` | `ABCDEFGHIJKLMN#1` |
| `ABCDEFGHIJKLMNOP-two.txt` | `ABCDEFGHIJKLMN#2` |

The first 35 shortened names in each directory get suffixes from `#1`
through `#9`, then `#A` through `#Z`. The next name uses the first 13
characters and `#10`. The counter continues through `#ZZ`. Beyond 1,295
shortened names in one directory, the drive shows the DOS 8.3 alias.
Unsupported characters are replaced with underscores and trigger shortening.
Full Unicode is unavailable.

**Reload the directory after making changes.** Shortcuts can be
renumbered. Check the current name before deleting or replacing a file.
For a reference in a program, you can also use the DOS 8.3 alias shown
on the PC, such as `ABCDEF~1.TXT`. When reading, `?` matches one
character and a trailing `*` matches the rest of the name. Wildcards
apply to 8.3 names.

## 3. Drive commands and directories

In direct mode, send a single command with `open`. For example, enter
the following lines to open the My Documents directory and list it.

```basic
open15,8,15,"cd:My Documents":close15
load"$",8
list
```

A subdirectory contains a `..` entry for its parent. The drive hides
the `.` entry. Move one level at a time. To reach `GAMES/ARCADE` from the
root, send `cd:games` followed by `cd:arcade`.

| Text sent on channel 15 | Action |
|---|---|
| `u0>m2` | Select PC mode and open the root directory. |
| `i` | In PC mode, check the disk again and return to the root. |
| `ui` or `u9` | Return the drive ROM's identification message (status 73) on channel 15. PC mode and the current directory stay selected. |
| `cd:games` or `cd/games` | Enter the GAMES directory. |
| `cd:..`, `cd←` or `cd:←` | Go up one level. The last two forms use the left-arrow key, code $5F. |
| `cd:/` or `cd/` | Return directly to the root. |
| `md:games` | Create a subdirectory. |
| `rd:games` | Remove an empty subdirectory. Move to its parent first. |
| `r:new.prg=old.prg` | Rename a file in the current directory. The new name goes on the left. |
| `s:old.prg` | Delete the named file without confirmation. |
| `v` or `v0` | Check the entire disk and free orphan clusters. Back up the disk first. |
| `u0>m0` | Return to CBM DOS and initialize the Commodore disk. |

Close data files before listing a directory, changing directories,
renaming or deleting files, creating or removing directories, or
switching modes. Inside a program, you can keep channel 15 open, send
commands with `print#15` and read the results with `input#15`.

```basic
10 open15,8,15,"u0>m2"
20 input#15,e,m$,t,s:print e;m$;t;s
30 if e<>0 then 70
40 print#15,"md:games"
50 input#15,e,m$,t,s:print e;m$;t;s
70 close15
```

## 4. Loading and saving programs

These examples assume PC mode is active and you are in the intended
directory. Each row is a separate operation.

| BASIC command | Action |
|---|---|
| `load"demo.prg",8` | Load at the start of BASIC memory. |
| `load"demo.prg",8,1` | Use the address stored in the first two bytes of the file. |
| `save"demo.prg",8` | Create a new program file. |
| `save"@0:demo.prg",8` | Replace an existing program file. |
| `verify"demo.prg",8` | Compare the file with the program in BASIC memory. |
| `verify"demo.prg",8,1` | Compare from the load address stored in the file. |

After `save`, check channel 15 for write errors. Then use `verify` before
editing the program. The C64 compares the bytes without replacing the
program in memory. A mismatch produces `?verify error` on the computer.

A PRG copied from a PC must start with a two-byte load address, low
byte first, followed by at least one data byte. The drive rejects shorter
files on the LOAD channel (secondary address 0) with error 62. Use a
data channel such as 2 to read files of any size.

When you use `@0:`, the drive releases the old clusters only after
writing the new directory entry. You need enough free space for **the
entire new file**. Close any channels reading the old file first.

### Native C128 mode

Use the same commands in BASIC 7.0. Close data files before `load` or
`verify`. The C128 automatically requests burst transfer for program
files. The drive looks up the file in the current FAT12 directory and
transfers it in Commodore blocks. `load"$",8` uses the ordinary
directory channel. You can also use `dload`, `dsave`, `bload`, `bsave`
and `directory`. After RUN/STOP you can retry LOAD immediately.

Programs that issue raw burst commands access physical sectors directly.
Close all files first. A subsequent file operation reopens the volume at
the root. Raw writes bypass FAT12 checks and can damage the filesystem.
Use `n0:label,id` for a full PC format.

### JiffyDOS LOAD speed on CBM and FAT12 disks

On the C64, JiffyDOS sped up a repeated 4 KiB LOAD by **8.04–17.00×
on CBM disks** and **6.34–7.59× on FAT12 disks**. The FAT12 fast
loader sends up to 256 bytes at a time directly from the sector
buffer. In native C128 mode the standard
KERNAL already uses burst LOAD, so the extra gain was smaller.

On the Plus/4 with JiffyDOS and a 16 KiB drive, the same LOAD took
**1.13 seconds on FAT12** and **0.49 seconds on CBM**. On the CBM
disk the entire test file fits on one track side. Repeated LOADs can
reuse both the directory and data without moving the head.
Both tables use PAL VICE cycles. To convert to seconds, divide by
1,773,447 on Plus/4 or 985,248 on C64 and C128. Speedup is the stock
time divided by the JiffyDOS time for the same disk format.

| Computer | Drive RAM | CBM stock | CBM JiffyDOS | Speedup | FAT12 stock | FAT12 JiffyDOS | Speedup |
|---|---:|---:|---:|---:|---:|---:|---:|
| C64 | 8 KiB | 8,326,252 | 1,036,018 | **8.04×** | 8,567,699 | 1,350,534 | **6.34×** |
| C64 | 16 KiB | 7,724,641 | 454,278 | **17.00×** | 8,289,183 | 1,091,627 | **7.59×** |
| C128 native | 8 KiB | 1,136,811 | 997,825 | **1.14×** | 1,683,675 | 1,588,369 | **1.06×** |
| C128 native | 16 KiB | 545,867 | 434,905 | **1.26×** | 1,433,616 | 1,329,911 | **1.08×** |
| Plus/4 | 8 KiB | 15,055,350 | 1,928,650 | **7.81×** | 15,456,527 | 2,505,376 | **6.17×** |
| Plus/4 | 16 KiB | 13,976,001 | 862,294 | **16.21×** | 15,018,246 | 2,001,838 | **7.50×** |

Stock pairs the standard computer KERNAL with a 318045-02-based drive
ROM. JiffyDOS pairs a 6.01 computer KERNAL with a 6.0-based drive ROM.
Both drive builds include the FAT12 patches. The 16 KiB builds use the
directory cache. The test selects CBM mode with `U0>M0` or PC mode with
`U0>M2` before timing.

The [VICE benchmark](tests/fat12-load-bench.py) loads the same
`PAYLOAD` PRG from the root of each otherwise empty disk, using device 8
and secondary address 1. It times the KERNAL LOAD call from $FFD5 to
its return. After one initial LOAD it takes the median of five more.
Each time it clears the destination and checks all 4096 bytes at
$4000–$4FFF. File size, disk layout and head position can change these
results. These measurements cover repeated LOADs in VICE only.

### JiffyDOS SAVE speed on CBM and FAT12 disks

For a 4 KiB SAVE on FAT12, JiffyDOS was **1.78–1.80×** as fast as the
stock pair on C64, **1.27×** on native C128 and **1.97–2.00×** on
Plus/4. The drive groups writes
on the same side of a track when saving a program. Both ROM families
use this optimization.

| Computer | Drive RAM | CBM stock | CBM JiffyDOS | Speedup | FAT12 stock | FAT12 JiffyDOS | Speedup |
|---|---:|---:|---:|---:|---:|---:|---:|
| C64 | 8 KiB | 7,127,100 | 3,731,661 | **1.91×** | 7,608,291 | 4,267,803 | **1.78×** |
| C64 | 16 KiB | 7,119,925 | 3,719,676 | **1.91×** | 7,631,891 | 4,250,207 | **1.80×** |
| C128 native | 8 KiB | 5,264,262 | 4,024,545 | **1.31×** | 5,814,191 | 4,561,597 | **1.27×** |
| C128 native | 16 KiB | 5,263,548 | 4,024,692 | **1.31×** | 5,814,434 | 4,561,603 | **1.27×** |
| Plus/4 | 8 KiB | 15,790,285 | 7,508,851 | **2.10×** | 16,873,452 | 8,428,049 | **2.00×** |
| Plus/4 | 16 KiB | 15,800,302 | 7,551,401 | **2.09×** | 16,829,958 | 8,524,441 | **1.97×** |

These are PAL VICE cycles from KERNAL SAVE ($FFD8) to its return.
The same benchmark with `--save` creates six new PRGs per disk and takes
the median of the last five. Each contains the two-byte address and the
same 4096 data bytes. File placement varies as the disk fills. CBM DOS
can finish writing the directory after SAVE returns, so the benchmark
flushes the CBM track cache outside the timed interval before checking
all six files. Check channel 15 after SAVE, even if BASIC reports no error.

## 5. Data files

The drive supports three readers, one writer or update channel, and the
command channel at the same time. In `open2,8,2`, the first 2 is the
logical file number in BASIC. The last 2 is the secondary address, which
selects a channel on the drive. Use channels 2–14 for data files.

| Example | Mode |
|---|---|
| `open2,8,2,"data.txt,s,r"` | Read from the beginning. |
| `open2,8,2,"data.txt,s,w"` | Create a file. An existing name returns error 63. |
| `open2,8,2,"@0:data.txt,s,w"` | Replace the previous contents, starting at byte zero. |
| `open2,8,2,"data.txt,s,a"` | Update an existing file. The initial position is at the end. |
| `open2,8,2,"data.txt,s,m"` | Update an existing file from byte zero without truncating it. |

Both `m` and `a` allow reading and writing on the same channel and require
an existing writable file. They share the single writer slot with `w`.
On this 1581 ROM, `m` is equivalent to opening with `a` and immediately
positioning at byte zero. This extends the read-only behavior of `m` for
ordinary FAT files on sd2iec.

The type hints `,s`, `,p` and `,u` are optional. You can use
`open2,8,2,"data.prg,s,r"` even when the directory says `prg`. Adding
`,s` leaves the extension unchanged. PC mode does not support REL files.

### Write, append and read two lines

Select PC mode and a directory that does not already contain `scores.txt`.
Enter this program and type `run`.

```basic
10 open15,8,15
20 open2,8,2,"scores.txt,s,w":gosub200
30 print#2,"alpha,42":close2:gosub200
40 open2,8,2,"scores.txt,s,a":gosub200
50 print#2,"beta,17":close2:gosub200
60 open2,8,2,"scores.txt,s,r":gosub200
70 for i=1 to 2:input#2,a$,n:print a$;n:next
80 close2:close15:end
200 input#15,e,m$,t,s
210 if e=0 then return
220 print e;m$;t;s:close2:close15:end
```

The program prints `alpha` with 42 and `beta` with 17. Use `input#` for
fields and `get#` for individual bytes. Check `st` immediately after
`get#`, before any other I/O. A value of 64 marks the end of the stream
and can accompany the last valid byte.

Closing a new file without writing creates a zero-byte file. When you
read it, the drive sends one zero byte with the end-of-information
signal. BASIC returns an empty string and `st=64`. A file containing a
single zero byte produces the same response.

## 6. Positioning a file with P

Modes `r`, `a` and `m` allow direct access to a byte in the file. Positions
start at **zero**. In a PRG, positions 0 and 1 address the two load
address bytes.

Send the command on channel 15 in the order shown below.

| Byte | Value |
|---|---|
| 1 | Unshifted `p`, PETSCII code $50. |
| 2 | Secondary address of the data channel, 0–14. Codes $60–$6E also work. |
| 3 onward | Absolute byte position, one to four bytes, least significant byte first. |

Omitted high bytes are zero. **End the binary command with a semicolon**
to suppress the carriage return, especially with a one- or two-byte
position. For example, `print#15,"p"chr$(2)chr$(13);` seeks to byte 13.
Three- and four-byte positions also accept a trailing carriage return.
On a 720 KiB disk the fourth position byte must be zero. For compatibility,
a fourth byte of 13 at the end of the command counts as a carriage return.

Mode `r` requires an existing byte. Modes `a` and `m` also accept a position equal to
the file length so you can append. An out-of-range position returns
error 50 and leaves the cursor unchanged. **Check the result of P
before writing.**

### Read, change and reread on one channel

This program replaces bytes 1 and 2 of `sample.bin` with `xy`. Use a
copy with at least three bytes and select PC mode first. The BASIC file
number is 7 and the drive channel is 2. The P command uses **2**.

```basic
10 open15,8,15
20 open7,8,2,"sample.bin,s,m":gosub300
30 get#7,a$:print a$
40 b=1:gosub200:print#7,"xy";
50 b=1:gosub200:get#7,a$:print a$
60 close7:gosub300:close15:end
200 h=int(b/65536):m=int(b/256)-256*h
210 l=b-256*m-65536*h
220 print#15,"p"chr$(2)chr$(l)chr$(m)chr$(h);
300 input#15,e,m$,t,s
310 if e=0 then return
320 print e;m$;t;s:close7:close15:end
```

Variable `b` sets the position. For example, `b=1024:gosub200` selects
the start of the second cluster. The semicolon in line 40 suppresses
the carriage return. Line 50 should read back `x`.

Reading and writing advance the same cursor. Writes replace bytes in
place and extend the file when they reach the end. To resume appending,
seek to the current file length or close the file and reopen it in mode `a`.

**Closing a file cannot undo writes.** The drive can write a modified
sector when it moves to the next sector or executes P. Always close
files before ejecting a disk. After writing, check the drive status
again after `close`.

## 7. Checking a disk and recovering space

Use `v` or `v0` in PC mode if an interrupted write has left clusters
allocated to files that no longer exist. **Make a backup first.** If you
want to recover lost files, use a PC recovery tool before running this
command. The drive frees their space for reuse.

Close all data channels and leave the disk in the drive until the
command finishes. Run this short program to check the status.

```basic
10 open15,8,15,"v"
20 input#15,e,m$,t,s:print e;m$;t;s
30 close15
```

The drive checks both FAT copies and walks every directory, starting at
the root. It frees unreachable clusters in both FATs and preserves bad
and reserved cluster markers. A clean disk needs no writes. After a
successful check, the current directory is the root. Use `load"$",8` and
`list` to see the new free count.

Error 71 means the drive found a problem such as a shared cluster, a
loop in a live chain, a file size inconsistent with its chain or an
invalid parent link. Mismatched FAT copies cause error 74. In these
cases validation stops before writing. Use a PC to investigate. The
command cannot reconstruct missing files or repair names. Interrupting
a write can leave the two FAT copies out of sync.

## 8. Formatting

**Both format commands erase the disk.** Check the device number and
the disk before proceeding. First select PC mode with `u0>m2`. A blank
disk may return a read error or error 75. PC mode remains active even
when the drive cannot mount the disk.

**Quick format requires a PC 720 KiB disk with a readable boot sector
and matching FAT12 layout parameters (BPB).** The drive checks these
parameters again before writing. A native 1581 disk normally gives
error 75. If the controller cannot read the sector header, it can report
error 20 first. Both errors stop quick format before it changes the disk.

If `u0>m2` reports error 74 because the FAT copies disagree or their
headers are damaged, you can still issue `n0:archive` to reuse the disk.
Quick format replaces the boot sector, both FATs and the root directory
without relying on the old FATs or directory. It leaves the physical
sector layout and data area unchanged, but all files become inaccessible.
Recover any files you need on a PC first. Use full format for a blank
disk, a Commodore disk or a disk with an incompatible BPB.

| Command on channel 15 | When to use it |
|---|---|
| `n0:archive` | Quick format a 720 KiB PC disk with a compatible BPB, even if the FATs are damaged. |
| `n0:archive,81` | Format and verify all tracks, then create FAT12. Supply a two-character ID after the comma. |

Use a label of 1–11 English letters or digits. The drive converts it to
uppercase. The following program performs a **full format** and prints
the result. Start with an empty BASIC program in PC mode. Check the
disk again before typing `run`.

```basic
10 open15,8,15,"n0:archive,81"
20 input#15,e,m$,t,s:print e;m$;t;s
30 close15
```

Wait for the operation to finish. After a successful format, check
the disk with `load"$",8` and `list`. In VICE, use a disposable copy
of a raw IMG file exactly 737,280 bytes long and an emulator build
with 1581 PC 720 KiB support.

## 9. Troubleshooting

C64 BASIC V2 requires a running program for `input#`. Typing it directly
at the `ready.` prompt produces `?illegal direct error`. Add these lines
after the operation you want to check. Skip line 900 if channel 15 is
already open.

```basic
900 open15,8,15
910 input#15,e,m$,t,s:print e;m$;t;s
920 close15
```

| Drive code | Meaning or action |
|---|---|
| 00 | Operation completed successfully. |
| 01 | Result of a scratch command (`s:`). |
| 20 | The controller reported a disk error. This can happen during SAVE too. One bad sector can affect all nine sectors on that side of the track. If a standard C64 LOAD keeps retrying, press RUN/STOP. Discard the partial load. |
| 26 | Check write protection, file attributes and the VFAT entry. |
| 30 / 33 | Check command syntax, name length and allowed characters. |
| 50 | Position outside the file. Check the length and open mode. |
| 62 | File or directory missing. Check the current directory, extension and shortcut. |
| 63 | Name already in use. Choose another name or use `@0:` to replace the file deliberately. |
| 64 | P cannot position this channel. Open a regular file in mode `r`, `a` or `m`. |
| 70 | Check the channel number and close unused files. |
| 71 | For `rd:`, check that the directory is empty. Otherwise check the disk on a PC. |
| 72 | Check for free clusters and space in the directory. |
| 74 | Check that the disk is present and ready. Check the FAT header and both copies of the FAT on a PC. |
| 75 | FORMAT ERROR. The boot sector was readable but its parameters do not match the supported 720 KiB FAT12 layout. |

The drive code on channel 15 and the BASIC variable `st` have different
meanings. For example, `st=64` after reading signals the end of the
stream. Drive error 64 on channel 15 indicates a file type or mode problem.

### Error 20 after SAVE or CLOSE

Stop writing and check the disk on a PC. A failed write can leave
different FAT copies or clusters allocated without a directory entry.
If the copies disagree, the drive refuses to mount the disk and reports
74. Make a backup before attempting repairs.

### Error 72 even when blocks are free

The root holds 112 directory entries, including the volume label if
present. A short name takes one entry. A name stored using VFAT needs
two adjacent entries for up to 13 characters or three for 14–16
characters, including the short alias. Even a name such as `MixEd.txt`
needs VFAT to preserve its spelling. Two free entries separated by
another file cannot hold this name.

Try a simple 8.3 name, free adjacent entries or use an existing
subdirectory. A subdirectory can grow if a free cluster is available.
Renaming a file may require room for the new name before the drive
releases the old entries.

If the disk has **zero free clusters**, a write can fail after a
successful `open`. Check channel 15 after `close` or `save`. A failed
write to a new VFAT file can leave an empty file because the drive
creates its directory entries at `open`. Check the listing before
retrying. Free space first, then use `@0:` to replace the empty file.

The drive has no clock. New files and directories use the fixed timestamp
**2026-12-19 12:00:00**. Writing to an existing file preserves its creation
time and sets its modification time to the same fixed value. Use another
way to identify the newest copy of a file.

## Choosing a ROM

If you already have the correct ROM, skip this section. Run these commands
from the project root. FAT12 is disabled by default.

| Hardware | Command | Output directory |
|---|---|---|
| Standard 1581, 8 KiB | `make FAT12=1 RAMBOARD=0` | `build/stock-ram/fat12/` |
| 1581 with RAMBOard, 16 KiB | `make FAT12=1 RAMBOARD=1 CACHE=directory` | `build/directory/fat12/` |

The ROM image is 32 KiB. To use your own JiffyDOS ROM, add the target
`jiffy` after `make`. See the [README](README.md#optional-pc-floppy-mode)
for setup instructions and VICE requirements.

## Source code and references

- [TIB DD-001 for the C64 by ytmytm](https://github.com/ytmytm/TIB-001-Cart)
  was an earlier reference for 720 KiB disk access. Its `src/`
  directory contains firmware for the original controller and its clone.
- [1581 FAT12 ROM source](fat12.asm) implements the commands described
  in this manual. The [VICE tests](tests/fat12.py) show how to check
  the resulting disk images with Linux tools.
- [Commodore 1581 DOS source](https://github.com/mist64/cbmsrc/tree/master/DOS_1581)
  and [All About Your 1581](https://www.the-dreams.de/aay81/INDEX.HTM)
  document the original drive routines and ROM layout.
- [Linux FAT code](https://github.com/torvalds/linux/blob/master/fs/fat/fatent.c)
  and [FatFs](https://github.com/zephyrproject-rtos/fatfs/blob/master/ff.c)
  show how to read and update packed 12-bit FAT entries, including entries
  that span two sectors.
- [sd2iec firmware sources](https://www.sd2iec.de/) provide a reference
  for directory commands, file modes and positioning. For the difference
  in mode `m`, see [section 5](#5-data-files).
