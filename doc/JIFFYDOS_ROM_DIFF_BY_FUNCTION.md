# JiffyDOS 1581 vs stock 318045-02: ROM differences by function

Byte differences between `rom/1581-rom.318045-02.bin` and `rom/JiffyDOS_1581.bin` mapped to 1581 ROM functions from **AAY1581.TXT** (All-About-Your 1581 ROM listing).

The unmodified 32 KiB JiffyDOS image tested here returns
`73,(C) 1989 JIFFYDOS 6.0 1581,00,00` on channel 15 after `UI`.
Its SHA-256 is `ed5fd5b75b204c7134b6294584b80cd2b68611393549f68d0b21c5b9d1818525`.

ROM base address: $8000. Total differing bytes: **1183**.

## Functions containing differences

| Routine start | Function / description | Diff count |
|---------------|------------------------|------------|
| $923E | Release an inactive buffer of a channel | 4 |
| $A602 | Error messages (DOS error text table) | 16 |
| $AB1D | Verify ROM signature (CRC test at boot) | 2 |
| $ABCF | ATN handling (IEC bus attention line) | 53 |
| $AF24 | Reset routine (power-on / reset vector) | 1 |
| $C0BE | JLCC: main controller routine (drive command loop) | 3 |
| $C5AF | Patches (e.g. disable interrupts during job execution) | 4 |
| $D549 | Copy data from cache to buffer | 6 |
| $DBC7 | Patches (IEC/bus code, shift counter, SDR init) | 1090 |
| $FF75 | DOS function jump table | 4 |

## Controller dispatch in the patched JiffyDOS ROM

The original JiffyDOS image matches revision 1 at all three locations in
[AAY1581's ROM comparison](https://www.the-dreams.de/aay81/ROMVER.HTM).
The RAMBOard patch already sets `$AF8C` to zero so both checksum paths
continue at `$AF8D`. The JiffyDOS build also follows revision 2 at `$C160`,
jumping to `$C5AF` for `SEI` and then `JMP ($0048)`.

In VICE, IRQs were already masked at dispatch in the original image with
both the standard C64 KERNAL and the JiffyDOS KERNAL. The IRQ/BRK handler
calls the controller through `$FF39`. JiffyDOS also calls it directly at
`$E409` during fast transfers, after the ATN handler sets I at `$ABCF`.
These tests did not reproduce a naturally occurring unmasked dispatch.

Run `tests/jiffy-irq.sh` with the local VICE build and your private drive
ROM to test the difference. The monitor clears I at `$C160` for the reset
job. At `$C2E7` the original image still has I clear and the patched image
has I set. This checks the mask at job entry only.

---

*Routine boundaries and names from `doc/AAY1581.TXT` (ROM-Listing section).*
