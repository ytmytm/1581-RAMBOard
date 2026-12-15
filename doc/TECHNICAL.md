# 1581 Full-Track Cache: Technical Specification

This document covers the optional `CACHE=cylinder` build. The default
[directory cache](../README.md#how-the-directory-cache-works) uses different
hooks. The WD177x and JiffyDOS changes in sections 5.14–5.16 apply to all
cache modes with the corresponding ROM and options.

## 1. Current state analysis

### 1.1. RAM memory map (`$0000-$1FFF`)

```
$0000-$00FF  Zero page (system variables, pointers, flags)
$0100-$01FF  6502 stack + tables (HDRS2, SIDS, jump vectors, WD177x commands)
$0200-$02FF  Command buffer, DOS tables, error buffer
$0300-$03FF  Buffer 0  (job $02)
$0400-$04FF  Buffer 1  (job $03)
$0500-$05FF  Buffer 2  (user buffer, job $04)
$0600-$06FF  Buffer 3  (job $05)
$0700-$07FF  Buffer 4  (job $06)
$0800-$08FF  Buffer 5  (job $07)
$0900-$09FF  Buffer 6  (job $08)
$0A00-$0AFF  Buffer 7  (BAM part 1, job $09)
$0B00-$0BFF  Buffer 8  (BAM part 2, job $0A)
$0C00-$1FFF  Track cache -- 5120 bytes = 20 pages
$1FFF        End of RAM
```

### 1.2. Disk geometry

| Parameter | Value | ROM source |
|---|---|---|
| Physical cylinders | 80 (0-79) | `$8E`/`$8F`: first/last phys. track |
| Sides per cylinder | 2 (0 and 1) | `$20`: side number |
| Physical sectors per side | 10 (numbered 1-10) | `$92`: sectors/track, `$BD06+Y` |
| Physical sector size | 512 bytes | `$91`: sector size code = 2 |
| Logical tracks | 80 (numbered 1-80) | `$90`: partition start track |
| Logical sectors per track | 40 (numbered 0-39) | `$75`: 40 sectors per track |
| Sectors 0-19 | side 0 of cylinder | `$CEDC`: `CMP $000C,Y` |
| Sectors 20-39 | side 1 of cylinder | `$CF04`: `LDA #$01` |

### 1.3. How the stock cache works

**Capacity**: 5120 bytes = 10 physical sectors x 512 B = **one side** of a cylinder = half a physical track = one logical track's worth of one side.

**Key variables**:

| Address | Name | Function |
|---|---|---|
| `$8B`/`$8C` | Cache-Start | Pointer to cache start (`$0C`/`$00` -> `$0C00`) |
| `$95` | Track im Cache | Physical track number in cache (`$80` = cache empty) |
| `$97` | Seite im Cache | Side number in cache (0 or 1) |
| `$96` | Aktuelle Seite | Side of current job |
| `$87` | Cache modified | b7=1: cache has been modified |
| `$9C`/`$9D` | Cache-Delay | Delayed cache write-back timer |
| `$9F`-`$A7` | Sektor-Pos | b0-6: sector position in cache (hi-byte), b7: T&S converted flag |

**Algorithm for READ_DV (`$80`) / WRITE_DV (`$90`)**:

1. Logical-to-physical conversion (JTRANS_TS @ `$CEDC`)
   - Logical sectors 0-19: side 0, phys. sector = log_sector / 2 + 1
   - Logical sectors 20-39: side 1, phys. sector = (log_sector - 20) / 2 + 1
2. Cache check (`$CF51`):
   - Is phys. track (`$01BC,Y`) == cached track (`$95`)?
   - Is job side (`$96`) == cached side (`$97`)?
   - If YES: copy data between cache and job buffer (no disk I/O)
   - If NO: proceed to full read/write
3. If cache modified (`$87` b7=1): flush cache to disk (`$C600`)
4. Read new logical track into cache (`$C900`)
5. Copy requested sector from cache to job buffer

**The bottleneck**: When a file spans both sides of the same cylinder (which is normal -- sectors 0-39 are on one logical track but on different physical sides), every transition between sector <=19 and >=20 forces:
- Flushing the entire cache (if modified)
- Reading the other side from disk
- Waiting for a full disk rotation


## 2. Goal

**Extend the cache from one side (5120 B) to a full physical cylinder (10240 B)**, eliminating cache reloads when switching between sides.

### 2.1. New cache layout

```
$0C00-$1FFF  Side 0 cache  (existing 5120 B = 20 pages of 256 B)
$2000-$33FF  Side 1 cache  (new 5120 B = 20 pages of 256 B)
             Total: 10240 B = 40 pages of 256 B
```

Required additional RAM: **`$2000-$33FF`** (5120 bytes, 20 pages).

### 2.2. Benefits of this layout

- Side 0 retains the same address range as before (`$0C00-$1FFF`)
- Minimizes changes to routines that operate on side 0
- Side 1 starts on a 256-byte page boundary (`$2000`), simplifying address arithmetic
- Full compatibility with existing job buffers (`$0300-$0BFF`)

### 2.3. New memory map

```
$0000-$00FF  Zero page (unchanged)
$0100-$01FF  Stack + tables (unchanged)
$0200-$02FF  DOS buffers (unchanged)
$0300-$0BFF  Buffers 0-8 (unchanged)
$0C00-$1FFF  Side 0 cache (5120 B) -- existing range
$2000-$33FF  Side 1 cache (5120 B) -- NEW RAM
```


## 3. How the original ROM identifies cache contents

The stock ROM uses two variables:

```
$95  Track im Cache    physical track (cylinder) number in cache
                       $80 = cache empty
$97  Seite im Cache    side number in cache (0 or 1)
```

On every sector read/write request, routine `$CF51` compares:
1. Is the job's track (`$01BC,Y`) == cached track (`$95`)?
2. Is the job's side (`$96`) == cached side (`$97`)?

If both match: cache hit. Otherwise: cache miss (flush old cache, read new track).

Variable `$96` (current job's side) is set by JTRANS_TS (`$CEDC`) based on the logical sector number:
- Sector 0-19 -> `$96` = 0 (side 0)
- Sector 20-39 -> `$96` = 1 (side 1)

Variable `$97` is set after a successful track read (`$C9D5: STA $97`) to remember which side was just loaded.

### How the patched ROM solves this

With the full-cylinder cache, both sides are always present:

1. **`$CF51` (cache hit)**: the side comparison (`$96` vs `$97`) is **removed**. Only the track comparison matters -- if the track matches, both sides are in cache.

2. **`$97`**: after reading a full cylinder, it is set to `$FF` meaning "both sides cached". This value is no longer used for comparisons (since the check was removed).

3. **JTRANS_TS (patch at `$C865`)**: instead of computing an offset of 0-19 (within one side), it computes 0-39 (within the full cylinder). Side 0 -> offset 0-19 (addresses `$0C00-$1FFF`, unchanged). Side 1 -> offset 20-39 (addresses `$2000-$33FF`, new area). The cache address now uniquely identifies a sector across both sides.


## 4. Prerequisites

- Additional RAM mapped at `$2000-$33FF` (5120 bytes)
- New code placed in free ROM area `$C865-$C8FF` (155 bytes available)
- Total usage of free area: 154 bytes of 155 available (1 byte free)
- The gap at `$C865-$C8FF` is identical in both the stock ROM (318045-02) and JiffyDOS 1581


## 5. Patch details

### 5.1. `$CB92` -- Cache boundary check

Routine `$CB8D` checks whether the computed cache address (`$4B`) exceeds the allocated RAM area. Original boundary: `$20` (end of RAM at `$1FFF`). New boundary: `$34` (`$33FF` + 1).

**Original code:**

```
CB8D: 18        CLC
CB8E: 65 8C     ADC $8C        ; + cache start hi ($0C)
CB90: 85 4B     STA $4B        ; cache pointer hi
CB92: C9 20     CMP #$20       ; >= $2000 ?     <-- CHANGED
CB94: B0 01     BCS $CB97      ; yes -> error
CB96: 60        RTS
```

**Change:**

```
Address  Orig.   New     Description
$CB92    $20     $34     New cache boundary: $3400
```

1 byte changed.

---

### 5.2. `$CF5A` -- Remove side comparison in cache-hit check

Routine `$CF51` checks whether the requested sector is in the cache buffer. Originally it compares both the track (`$95`) AND the side (`$97`). After the modification, both sides are in cache, so the side comparison is unnecessary.

**Original code:**

```
CF51: A4 99     LDY $99          ; 2-byte job index
CF53: B9 BC 01  LDA $01BC,Y      ; job's physical track
CF56: C5 95     CMP $95           ; == cached track?
CF58: D0 09     BNE $CF63         ; no -> return (cache miss)
CF5A: A5 96     LDA $96           ; job's side            \
CF5C: C5 97     CMP $97           ; == cached side?        | REMOVED
CF5E: D0 03     BNE $CF63         ; no -> return           /
CF60: 4C 64 CF  JMP $CF64         ; cache hit -> copy data
CF63: 60        RTS
```

**New code:**

```
CF5A: 4C 64 CF  JMP $CF64         ; CACHE HIT (skip side comparison)
CF5D-CF5F: unchanged, skipped by the jump
```

**Change:**

```
Address      Orig.              New                Description
$CF5A-CF5C   A5 96 C5          4C 64 CF           JMP $CF64
```

3 bytes changed in place.

---

### 5.3. `$CF15` -- JTRANS_TS: new cache offset for side 1

Routine JTRANS_TS converts logical T&S to physical and computes the sector's position in the cache buffer. Originally, both sides of the same cylinder use the same offset range 0-19 (256-byte pages), since only one side fits in cache.

After modification: side 0 uses offsets 0-19, side 1 uses offsets 20-39. The cache position now uniquely identifies a sector across both sides.

**Interception point (in original ROM):**

After computing `sector_within_side` (0-19) in A:

```
CF15: 09 80     ORA #$80          ; set T&S conversion flag
CF17: 95 9F     STA $9F,X         ; store cache position
CF19: 29 7F     AND #$7F          ; remove flag (continue with phys sector calc)
```

Replace `$CF15-$CF17` (3 bytes) with a jump to the new routine:

```
CF15: 4C 65 C8  JMP $C865         ; -> JTRANS_TS patch
```

**Change in ROM:**

```
Address      Orig.      New          Description
$CF15-CF17   09 80 95   4C 65 C8     JMP $C865
```

3 bytes changed.

**New code in free area (`$C865-$C87C`):**

```
; JTRANS_TS patch
; Input:  A = sector_within_side (0-19)
;         X = job number (from $83)
;         Y = $99 (2-byte index, MUST be preserved!)
; Output: $9F,X = cache offset | $80  (0-19 or 20-39, + flag)
;         A = sector_within_side (original, for further calculations)
;         Jump to $CF19

C865: 85 39     STA $39           ; save sector_within_side in $39
C867: A5 96     LDA $96           ; get side number (0 or 1)
C869: F0 07     BEQ $C872         ; side 0 -> skip offset addition

; Side 1: add offset $14 (20 pages) to cache position
C86B: A5 39     LDA $39           ; load sector_within_side
C86D: 18        CLC
C86E: 69 14     ADC #$14          ; + 20 = offset 20-39
C870: D0 02     BNE $C874         ; always taken (A=20..39, never zero)

; Side 0: use original sector_within_side
C872: A5 39     LDA $39           ; A = sector_within_side (0-19)

; Common path: store position and restore original value
C874: 09 80     ORA #$80          ; set "T&S converted" flag
C876: 95 9F     STA $9F,X         ; store position in cache table
C878: A5 39     LDA $39           ; restore original sector_within_side
C87A: 4C 19 CF  JMP $CF19         ; return to ROM (AND #$7F -> phys sector calc)
```

24 bytes (`$C865-$C87C`).

**Example -- side 0, sector 5:** `sector_within_side` = 5, `$96` = 0 -> BEQ taken -> A = 5, `$9F,X` = `$85`, cache address: `$0C` + 5 = `$11` -> `$1100` (within `$0C00-$1FFF`).

**Example -- side 1, logical sector 25:** `sector_within_side` = 5, `$96` = 1 -> BEQ not taken -> A = 5 + `$14` = `$19` (25), `$9F,X` = `$99`, cache address: `$0C` + `$19` = `$25` -> `$2500` (within `$2000-$33FF`).

---

### 5.4. Job dispatch table -- redirect READ/WRITE through wrapper

Routine `$C900` is shared by jobs READ_DV (`$80`), WRITE_DV (`$90`), TREAD_DV (`$AA`), TWRT_DV (`$AC`), TPREAD_DV (`$B2`), TPWRT_DV (`$B4`).

Logical jobs (READ, WRITE, TREAD, TWRT) must go through a wrapper that forces side 0 before entering the read/write loop. Physical track jobs (TPREAD, TPWRT) enter `$C900` directly, operating on the specified side.

**Wrapper in free area (`$C87D-$C886`):**

```
C87D: A9 00     LDA #$00          ; side 0
C87F: 85 96     STA $96           ; set current side = 0
C881: 20 C0 CF  JSR $CFC0         ; select side 0 (WD177x hardware)
C884: 4C 00 C9  JMP $C900         ; proceed to original read routine
```

10 bytes (`$C87D-$C886`).

**Changes in job address table (`$C1A5`):**

```
Address      Orig.    New      Job
$C1A5-C1A6   00 C9    7D C8    READ_DV  ($80) routine 00
$C1B5-C1B6   00 C9    7D C8    WRITE_DV ($90) routine 08
$C1DB-C1DC   00 C9    7D C8    TREAD_DV ($AA) routine 1B
$C1DD-C1DE   00 C9    7D C8    TWRT_DV  ($AC) routine 1C
```

Jobs TPREAD_DV (`$B2`, `$C1DF`) and TPWRT_DV (`$B4`, `$C1E1`) keep `00 C9` (`$C900`) -- they operate on physical parameters and a specific side.

8 bytes changed (4 x 2 address bytes).

---

### 5.5. `$C9DC` -- Read exit: read second side

After reading one side into the cache, routine `$C900` ends at `$C9DB`:

```
C9D3: A5 96     LDA $96           ; current side
C9D5: 85 97     STA $97           ; store as cached side
C9D7: A5 88     LDA $88           ; track
C9D9: 85 95     STA $95           ; store as cached track
C9DB: 4C E2 CD  JMP $CDE2         ; end job            <-- TARGET CHANGED
C9DE: 4C CC CD  JMP $CDCC         ; error handler      <-- TARGET CHANGED
```

**Changes in ROM:**

```
Address      Orig.    New      Description
$C9DC-C9DD   E2 CD    87 C8    Success -> read patch ($C887)
$C9DF-C9E0   CC CD    AA C8    Error   -> error patch ($C8AA)
```

4 bytes changed (2 x 2 address bytes).

**Read exit patch in free area (`$C887-$C8A9`):**

```
; Read exit patch
; Entry: $C9D3-$C9D9 already executed ($97=side, $95=track)
; Logic: if logical job and side 0 -> read side 1
;        if physical job -> finish normally

C887: A6 83     LDX $83           ; job number
C889: B5 9F     LDA $9F,X         ; conversion flag in b7
C88B: 10 1A     BPL $C8A7         ; b7=0: physical job -> finish normally

; Logical job: check which side was just read
C88D: A5 96     LDA $96           ; current side
C88F: D0 0E     BNE $C89F         ; side 1 -> both sides read

; Side 0 read. Now read side 1:
C891: A9 20     LDA #$20
C893: 85 8C     STA $8C           ; cache base = $20 (side 1 data from $2000)
C895: A9 01     LDA #$01
C897: 85 96     STA $96           ; current side = 1
C899: 20 C0 CF  JSR $CFC0         ; select side 1 (hardware)
C89C: 4C 00 C9  JMP $C900         ; re-enter read loop
                                  ; (reads side 1 into $2000-$33FF)

; Both sides read (return after reading side 1):
C89F: A9 0C     LDA #$0C
C8A1: 85 8C     STA $8C           ; restore cache base ($0C00)
C8A3: A9 FF     LDA #$FF
C8A5: 85 97     STA $97           ; $97 = $FF: "both sides cached"

; Finish job normally (also for physical jobs):
C8A7: 4C E2 CD  JMP $CDE2         ; original return (check next jobs)
```

35 bytes (`$C887-$C8A9`).

**Key trick**: temporarily changing `$8C` from `$0C` to `$20`. Routine `$C900` uses `$8C` as the cache base (through `$CFB7` and `$CB8D`). After the change: `$CFB7` sets the cache pointer to `$2000` instead of `$0C00`, `$CB8D` computes sector addresses from `$2000` upward, and the wrap-around at `$C9AE` returns to `$2000`. After reading side 1, `$8C` is always restored to `$0C`.

The controller can run through timer B, BRK or a direct JiffyDOS call.
At job dispatch the patched ROM masks IRQs (section 5.16). The read and
error exits must both restore `$8C` before the next job uses the cache.

---

### 5.6. Error handler -- restore `$8C` (`$C8AA-$C8B2`)

If an error occurs during side 1 read/write, `$8C` may be `$20` instead of `$0C`. The error patch restores it before entering the standard error handler.

```
C8AA: 48        PHA               ; save error code
C8AB: A9 0C     LDA #$0C
C8AD: 85 8C     STA $8C           ; restore cache base
C8AF: 68        PLA               ; restore error code
C8B0: 4C CC CD  JMP $CDCC         ; original error handler
```

9 bytes (`$C8AA-$C8B2`). Safe even when `$8C` is already `$0C` (idempotent write).

---

### 5.7. `$C6D2` -- Write exit: write second side (`$C8B3-$C8D2`)

After writing one side of the cache to disk, routine `$C600` ends:

```
C6CF: F0 03     BEQ $C6D4         ; no error -> verify
C6D1: 4C CC CD  JMP $CDCC         ; error -> end       <-- TARGET CHANGED
C6D4: 4C E1 C9  JMP $C9E1         ; verify             <-- TARGET CHANGED
```

**Changes in ROM:**

```
Address      Orig.    New      Description
$C6D2-C6D3   CC CD    AA C8    Write error -> error patch ($C8AA)
$C6D5-C6D6   E1 C9    B3 C8    Write ok -> write patch ($C8B3)
```

4 bytes changed.

**Write exit patch in free area (`$C8B3-$C8D2`):**

```
C8B3: A5 96     LDA $96           ; which side was written?
C8B5: D0 0E     BNE $C8C5         ; side 1 -> both sides written

; Side 0 written. Write side 1:
C8B7: A9 20     LDA #$20
C8B9: 85 8C     STA $8C           ; cache base = $20
C8BB: A9 01     LDA #$01
C8BD: 85 96     STA $96           ; current side = 1
C8BF: 20 C0 CF  JSR $CFC0         ; select side 1 (hardware)
C8C2: 4C 00 C6  JMP $C600         ; re-enter write loop

; Both sides written:
C8C5: A9 0C     LDA #$0C
C8C7: 85 8C     STA $8C           ; restore cache base
C8C9: A9 00     LDA #$00
C8CB: 85 96     STA $96           ; reset side to 0 (for verify)
C8CD: 20 C0 CF  JSR $CFC0         ; select side 0 (hardware)
C8D0: 4C DD C8  JMP $C8DD         ; -> VerifyBoth
```

32 bytes (`$C8B3-$C8D2`).

---

### 5.8. `$C129` -- Cache write preparation (force side 0)

The controller at `$C119-$C12E` checks whether the cache needs to be flushed to disk. If so, the original code loads the side number from `$97` and calls `$C600`. After modification, we always start from side 0.

**Original code:**

```
C129: A5 97     LDA $97           ; cached side
C12B: 20 C0 CF  JSR $CFC0         ; select that side
C12E: 4C 00 C6  JMP $C600         ; write cache
```

**New code:**

```
C129: 4C D3 C8  JMP $C8D3         ; -> cache write prep patch
C12C-C130: unchanged, skipped by the jump
```

**Change:**

```
Address      Orig.                New                 Description
$C129-C12B   A5 97 20            4C D3 C8            JMP patch
```

3 bytes changed.

**Patch in free area (`$C8D3-$C8DC`):**

```
C8D3: A9 00     LDA #$00          ; side 0
C8D5: 85 96     STA $96           ; set current side = 0
C8D7: 20 C0 CF  JSR $CFC0         ; select side 0 (hardware)
C8DA: 4C 00 C6  JMP $C600         ; write cache (starting from side 0)
```

10 bytes (`$C8D3-$C8DC`).

---

### 5.9. `$C9E1`/`$CA00` -- Verify both sides (`$C8DD-$C8FE`) + `$CAE1` patch

After writing both sides to disk (section 5.7), routine WRTVER_DV (`$C9E1`) verifies one side by calling `$CA00`. Originally only side 0 is checked. The patch adds verification of side 1.

**VerifyBoth in free area (`$C8DD-$C8FE`):**

```
C8DD: 24 8D     BIT $8D          ; verify enabled ($8D b7)?
C8DF: 10 1B     BPL $C8FC        ; no -> skip both verifications

; Verify side 0 ($8C=$0C, $96=0, side 0 already selected):
C8E1: 20 DC CB  JSR $CBDC        ; wait 1.6ms
C8E4: 20 00 CA  JSR $CA00        ; verify side 0

; Switch to side 1 and verify:
C8E7: A9 20     LDA #$20
C8E9: 85 8C     STA $8C          ; cache base = $20
C8EB: A9 01     LDA #$01
C8ED: 85 96     STA $96          ; side 1
C8EF: 20 C0 CF  JSR $CFC0        ; select side 1 (hardware)
C8F2: 20 DC CB  JSR $CBDC        ; wait 1.6ms
C8F5: 20 00 CA  JSR $CA00        ; verify side 1

; Restore state:
C8F8: A9 0C     LDA #$0C
C8FA: 85 8C     STA $8C          ; restore cache base

C8FC: 4C EB C9  JMP $C9EB        ; ASL $87 + JMP $CDE2
```

34 bytes (`$C8DD-$C8FE`). 1 byte free at `$C8FF`.

**`$CAE1` patch -- verify error handler with `$8C` restoration:**

Routine `$CA00` has two error paths, both ending at `$CAE1: JMP $CDCC`. If an error occurs during side 1 verification (`$8C=$20`), `$8C` must be restored. We redirect `$CAE1` through ErrorExit (`$C8AA`).

```
Address      Orig.    New      Description
$CAE1-CAE3   CC CD    AA C8    JMP ErrorExit (instead of JMP $CDCC)
```

ErrorExit: `PHA`, `LDA #$0C`, `STA $8C`, `PLA`, `JMP $CDCC` -- restores `$8C` and preserves the error code in A.

Safe for all callers of `$CA00`: FORMAT_DV (`$C3CB`) and FORMATDK_DV (`$CB4F`) both have `$8C=$0C`, making the restore a no-op.

---

### 5.10. `$C571` -- SIDE_DV: protect `$97` marker

Job SIDE_DV (`$9C`) sets the cached side (`$97`) and switches the side in the WD177x controller. With a full cache, `$97` should be `$FF` (both sides), and SIDE_DV would overwrite it with 0 or 1.

**Original code:**

```
C571: 85 97     STA $97           ; store as cached side    <-- PROBLEM
C573: 20 C0 CF  JSR $CFC0         ; switch side (hardware)
```

**New code:**

```
C571: EA        NOP               ; don't overwrite $97
C572: EA        NOP
```

2 bytes changed. Hardware side select (`$CFC0`) unchanged.

---

### 5.11. `$C59E` -- BUFMOVE_DV: protect `$97` marker

Job BUFMOVE_DV (`$9E`) copies data between cache and job buffer. In the "data TO cache" branch (b7=1 in `$39`), it sets `$97` to the value from the `$01CE,Y` table -- which would overwrite the `$FF` marker.

**Original code:**

```
C59E: 85 97     STA $97           ; store cached side    <-- PROBLEM
C5A0: 20 A4 CE  JSR $CEA4         ; copy data
```

**New code:**

```
C59E: EA        NOP               ; don't overwrite $97
C59F: EA        NOP
```

2 bytes changed. Data copying (`$CEA4`/`$CEAF`) is unaffected -- cache addressing comes from `$4A`/`$4B` (set based on logical sector and `$8C`), not from `$97`.

---

### 5.12. `$ABBC` -- Disable ROM CRC-16 checksum

Bytes `$8000-$8003` contain the ROM checksum. At boot, the routine ending at `$ABBC-$ABC7` compares the computed checksum (in Y,X) with the value at `$8000`/`$8001`. If it doesn't match, it jumps to `$ABC8` (LED flash, drive lockup). After modifying the ROM, the stored checksum is no longer valid, so verification must be disabled.

**Original code:**

```
ABBC: CC 00 80  CPY $8000        ; computed checksum (lo) == ROM?
ABBF: D0 07     BNE $ABC8        ; no -> lockup
ABC1: EC 01 80  CPX $8001        ; computed checksum (hi) == ROM?
ABC4: D0 02     BNE $ABC8        ; no -> lockup
ABC6: 28        PLP
ABC7: 60        RTS              ; ROM OK
```

**New code:**

```
ABBC: 28        PLP               ; restore status (as if "ROM OK")
ABBD: 60        RTS               ; exit -- skip verification
```

**Change:**

```
Address      Orig.    New      Description
$ABBC-ABBD   CC 00    28 60    PLP; RTS (skip checksum verification)
```

2 bytes changed. Remaining bytes (`$ABBE-$ABC7`) are dead code.

---

### 5.13. `$AF8B` -- Disable additive ROM checksum (reset routine)

In addition to CRC-16 (`$AB1D`/`$ABBC`), the reset routine (`$AF24`) contains a **second** integrity check: a simple additive checksum of all bytes `$8002-$FFFF`. If the result is non-zero, the `BNE` at `$AF8B` jumps to the error handler (`$AFC7` -> `$AEF5`: LED flash, drive lockup).

In the stock ROM (318045-02), Commodore disabled this test: `BNE $AF8D` (offset `$00` = branch to next instruction = NOP).

JiffyDOS **re-enables** this test: `BNE $AFC7` (offset `$3A`), because JiffyDOS bytes are chosen so the sum equals zero. After our modification, the sum is no longer zero, so the test fails and the drive locks up.

**Original code (reset routine, `$AF87-$AF8D`):**

```
AF87: 69 FF     ADC #$FF          ; add $FF to sum
AF89: 85 47     STA $47           ; store result
AF8B: D0 00     BNE $AF8D         ; (318045-02) offset=0, test disabled
AF8B: D0 3A     BNE $AFC7         ; (JiffyDOS) offset=$3A, jump to error!
AF8D: A9 01     LDA #$01          ; continue initialization...
```

**New code:**

```
AF8B: D0 00     BNE $AF8D         ; offset=0, always falls through
```

**Change:**

```
Address  Orig.        New      Description
$AF8B    D0 3A        D0 00    BNE *+2 (disable additive checksum test)
         (JiffyDOS)
$AF8B    D0 00        D0 00    (318045-02: unchanged, already disabled)
```

1 byte changed (JiffyDOS only). Safe for stock ROM where `$AF8B` already contains `D0 00`.


### 5.14. WD1772 step rate (`WD1772_FAST=1`)

With J1 open, the [original reset routine](https://github.com/mist64/cbmsrc/blob/master/DOS_1581/mrout.src#L67-L80)
increments the five Type I command bytes at `$01DA–$01DE`. The replacement
loop at `$C377` ORs each byte with `$03`, selecting 3 ms instead of 12 ms on
a WD1772. The final DEY sets Z, so BEQ goes directly to `$C38B`. With J1
closed the original BNE at `$C375` skips the loop and retains 6 ms.

### 5.15. Write precompensation (`PRECOMP_FIX=1`)

The [original routine](https://github.com/mist64/cbmsrc/blob/master/DOS_1581/msub.src#L629-L647)
subtracts the first sector ID. The patch subtracts the first physical
track ID (`$8E`). Selecting a CBM partition changes `$90` and leaves `$8E`
unchanged. At cylinder 43 and above, BCS selects the path that clears
bit 1 of WRITE SECTOR and WRITE TRACK, enabling precompensation. Below
43, ORA and STA preserve the clear carry so BCC skips the enable path.
Formatting and cache writes already call `$CFE3`. SP_WRITE now uses five
NOP bytes to call it with the verified target cylinder from `$88`.

### 5.16. JiffyDOS controller dispatch

JiffyDOS 6.0 calls the controller directly at `$E409` during fast transfers.
As in 318045-02, the jump at `$C160` now goes through `SEI` at `$C5AF`
before `JMP ($0048)`. This adds five drive cycles. The [IRQ test](JIFFYDOS_ROM_DIFF_BY_FUNCTION.md#controller-dispatch-in-the-patched-jiffydos-rom)
verified the mask with I deliberately cleared. Normal transfers already
had I set in the original JiffyDOS image.

## 6. Complete hex dump of new code (`$C865-$C8FE`)

```
Addr.  Hex                                       Description
C865:  85 39 A5 96 F0 07 A5 39 18 69 14 D0 02    JTRANS_TS patch
C872:  A5 39 09 80 95 9F A5 39 4C 19 CF           (24 bytes)

C87D:  A9 00 85 96 20 C0 CF 4C 00 C9              Wrapper (10 bytes)

C887:  A6 83 B5 9F 10 1A A5 96 D0 0E A9 20       Read exit patch
C893:  85 8C A9 01 85 96 20 C0 CF 4C 00 C9        (35 bytes)
C89F:  A9 0C 85 8C A9 FF 85 97 4C E2 CD

C8AA:  48 A9 0C 85 8C 68 4C CC CD                 Error patch (9 bytes)

C8B3:  A5 96 D0 0E A9 20 85 8C A9 01 85 96       Write exit patch
C8BF:  20 C0 CF 4C 00 C6 A9 0C 85 8C A9 00       (32 bytes)
C8CB:  85 96 20 C0 CF 4C DD C8                    (JMP VerifyBoth)

C8D3:  A9 00 85 96 20 C0 CF 4C 00 C6              Write prep (10 bytes)

C8DD:  24 8D 10 1B 20 DC CB 20 00 CA A9 20       VerifyBoth
C8E9:  85 8C A9 01 85 96 20 C0 CF 20 DC CB       (34 bytes)
C8F5:  20 00 CA A9 0C 85 8C 4C EB C9

C8FF:  FF  (1 byte free)
```


## 7. Changes outside the full-cylinder code block

The table shows differing bytes for `CACHE=cylinder` with both WD177x fixes
enabled. Only the JiffyDOS image needs the three revision 2 changes.

```
Address      Original          Patched           Purpose
$ABBC-ABBD   CC 00             28 60             Skip ROM CRC
$AF8C        3A                00                Ignore additive checksum (JiffyDOS)
$C129-C12B   A5 97 20          4C D3 C8          Jump to write preparation
$C160-C162   6C 48 00          4C AF C5          Redirect dispatch (JiffyDOS)
$C1A5-C1A6   00 C9             7D C8             READ_DV
$C1B5-C1B6   00 C9             7D C8             WRITE_DV
$C1DB-C1DE   00 C9 00 C9       7D C8 7D C8       TREAD_DV and TWRT_DV
$C377-C37B   EE DA 01 EE DB    A0 05 B9 D9 01    WD1772 loop
$C37C-C380   01 EE DC 01 EE    09 03 99 D9 01    Set step-rate bits
$C381-C385   DD 01 EE DE 01    88 D0 F5 F0 05    Loop and branch to success
$C571-C572   85 97             EA EA             Preserve side marker
$C59E-C59F   85 97             EA EA             Preserve side marker
$C5AF-C5B2   FF FF FF FF       78 6C 48 00       Mask IRQs and dispatch (JiffyDOS)
$C6D2-C6D3   CC CD             AA C8             Write error
$C6D5-C6D6   E1 C9             B3 C8             Write success
$C72E-C732   EA EA EA EA EA    A5 88 20 E3 CF    SP_WRITE precompensation
$C9DC-C9DD   E2 CD             87 C8             Read success
$C9DF-C9E0   CC CD             AA C8             Read error
$CAE2-CAE3   CC CD             AA C8             Verify error
$CB93        20                34                Cache boundary
$CF15-CF17   09 80 95          4C 65 C8          JTRANS_TS
$CF5A-CF5C   A5 96 C5          4C 64 CF          Skip side comparison
$CFE5        94                8E                Subtract first track ID
$CFE8        90                B0                Enable from cylinder 43
$CFFA        B0                90                Skip enable below cylinder 43
```

Outside `$C865–$C8FE`, 57 bytes differ in Commodore DOS and 65 in JiffyDOS.
The 154-byte code block changes 153 bytes because one byte already equals
`$FF`. The totals are 210 and 218 differing bytes respectively.

## 8. Routines that do NOT require changes

### FORMAT_DV (`$C3BB`)

Formats one side. Optimization (formatting both sides in one job) is possible but not required -- formatting happens once, and the existing mechanism (two separate FORMAT jobs, one per side) works correctly with the full cache.

### Burst Read/Write (`$BB11`, `$BC01`)

Burst commands use the same cache mechanisms as standard commands (JTRANS_TS, `$CF51`, `$C900`/`$C600`). The JTRANS_TS (section 5.3) and `$CF51` (section 5.2) patches already handle the extended cache, so burst procedures should work correctly without additional changes.

### Burst Dump Cache (`$BF02`)

This procedure sends cache contents over the FSM bus. The client expects 5120 bytes (original cache size), so changing to 10240 would break the protocol. Left unchanged.


## 9. Execution flow -- reading a logical sector (with verify)

```
Job READ_DV ($80) with logical sector e.g. 25 (side 1)
  |
  v
JTRANS_TS ($CEDC)
  - phys track = log_track - 1
  - sector 25: side 1, sector_within_side = 5
  - PATCH C865: cache offset = 5 + 20 = 25 ($19)
  - $9F,X = $19 | $80 = $99
  - $96 = 1 (side 1)
  - phys sector = 5/2 + 1 = 3
  |
  v
CF51: cache hit?
  - track == $95?  No (cache empty/$80)  -> cache miss
  |
  v
Controller: flush old cache, seek, ...
  |
  v
Dispatch -> WRAPPER ($C87D)
  - force side 0: $96 = 0, CFC0(side 0)
  - JMP $C900
  |
  v
C900: read 10 sectors of side 0 into $0C00-$1FFF
  |
  v
C9DB -> PATCH READ ($C887)
  - $9F,X b7=1 (logical job)
  - $96 = 0 (side 0)
  - set $8C = $20, $96 = 1, CFC0(side 1)
  - JMP $C900
  |
  v
C900: read 10 sectors of side 1 into $2000-$33FF
  |
  v
C9DB -> PATCH READ ($C887)
  - $9F,X b7=1 (logical job)
  - $96 = 1 (side 1)
  - restore $8C = $0C
  - $97 = $FF (both sides cached)
  - JMP $CDE2
  |
  v
Controller: re-scan job queue
  |
  v
CF51: cache hit?
  - track == $95?  YES
  - (skip side comparison -- patch CF5A)
  - CACHE HIT -> copy sector 25 from cache ($2500) to job buffer
  |
  v
Job complete. Any further access to sector 0-39 of THIS track
is INSTANT (cache hit, no disk I/O).
```


## 10. Performance impact

### Worst case (stock firmware, no modification)

Sequential read of a full logical track (40 sectors):
- Sectors 0-19: 1 track read (~200 ms rotation)
- Transition to sector 20: FLUSH cache + READ other side (~400 ms)
- Sectors 20-39: served from cache
- **Total: ~600 ms** per full track

### After modification

Sequential read of a full logical track (40 sectors):
- First access: read BOTH sides (~400 ms: 200 ms side 0 + 200 ms side 1)
- All 40 sectors: from cache, NO disk I/O
- **Total: ~400 ms** per full track

**Savings: ~33%** for sequential full-track access.

### Typical case -- file read

Files spanning both sides of a cylinder (which is the norm):
- Without modification: every side transition = ~400 ms penalty
- With modification: side transitions are free (data in cache)
- **Savings: up to 50%** read time for files spanning both sides

### Cost

- First track access is ~200 ms SLOWER (reading 2 sides instead of 1)
- If a file uses only one side, this is wasted time
- Cache write-back takes longer (2 sides to write)
- Possible future optimization: lazy load of second side (read only when needed)


## 11. Alternative approaches (considered, not implemented)

### Lazy load of second side

Instead of reading both sides immediately, read only the requested side and defer the other until needed. Requires a new flag scheme for `$97` (`$00`=side 0 only, `$01`=side 1 only, `$FF`=both). Increases code complexity.

**Benefit**: no penalty when accessing only one side.

### Dual modification flags

Two independent flags: "side 0 modified" and "side 1 modified". Only the modified side is flushed to disk.

**Benefit**: faster cache write-back when only one side was written.

### Full combination (lazy load + dual flags)

Best performance but highest code complexity. Starting with the simple version (always both sides) was chosen, with optimization deferred if needed.


## 12. Hardware modification -- address decoder and RAM

Reference: [1581 schematic, sheet 15](https://www.zimmers.net/anonftp/pub/cbm/schematics/drives/new/1581/1581-15.gif)

### Original state

Address decoder U6 (74LS139, half of the chip):

```
Inputs:      A13 -> A (mux input 0)
             A14 -> B (mux input 1)
Gate /G:     A15 (active low -- decoder active only when A15=0,
             i.e. in range $0000-$7FFF)

Outputs:
  /Y0  A13=0, A14=0  ->  $0000-$1FFF  connected to RAM U3 /OE
  /Y1  A13=1, A14=0  ->  $2000-$3FFF  UNCONNECTED (free)
  /Y2  A13=0, A14=1  ->  $4000-$5FFF  CIA (U5)
  /Y3  A13=1, A14=1  ->  $6000-$7FFF  WD177x (U4)
```

RAM chip U3 is a 6264 (8K x 8 bit SRAM). Address lines A0-A12 connected directly to the CPU bus. `/OE` comes from U6 `/Y0`.

RAM is visible ONLY at `$0000-$1FFF` (8K).

### Goal: RAM at `$0000-$3FFF` (16K)

We need RAM to respond to `$0000-$3FFF`, i.e. when A15=0 and A14=0 (regardless of A13).

### Method 1: Piggy-back second 6264 (simplest)

Use a second 6264 (8K RAM). Bend pins 20 and 22 up so they do not go into the U3 socket. Piggy-back all other pins onto the existing RAM U3. Connect pins 20 and 22 of the new chip to each other and to U6 pin 5 (`/Y1`). No diodes or resistor.

Note: with U3 in a socket the two-chip stack may be too tall to clear the drive mechanism in some 1581 units; it may fit in an original 1581 or if U3 is soldered in.

### Method 2: 62256 with diode AND gate

Replace the 8K 6264 with a 32K 62256. Build an AND gate using two diodes (e.g. 1N4148) and a pull-up resistor, combining U6 pins 4 (`/Y0`) and 5 (`/Y1`) to drive `/CE` and `/OE` of the 62256. Connect U6 pin 2 (A13) to the RAM's A13 input.

See [the main README](../README.md) for the wiring diagram.

### VICE emulator

The [VICE patch](../vice-1581-ram-expansion.patch) maps expansion RAM at
`$2000–$3FFF` and selects the WD1770 or WD1772 step-rate table at drive
reset. For the ROM probe at `$4008`, the low byte of the 8520 event counter
counts drive clock cycles with J1 closed and holds the written value with
J1 open. This models the low-byte probe only. It does not implement a full
24-bit 8520 counter or magnetic write precompensation. See the
[VICE options](../README.md#testing-in-vice).

---

*Specification based on the ROM disassembly from AAY1581.TXT v0.13 (All About Your 1581 by Ninja/The Dreams, 2002-2005) with comments by Peter Steiner. All addresses and opcodes verified against the original listing.*
