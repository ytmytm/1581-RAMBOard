# JiffyDOS 1581 vs stock 318045-02: ROM differences by function

Byte differences between `rom/1581-rom.318045-02.bin` and `rom/JiffyDOS_1581.bin` mapped to 1581 ROM functions from **AAY1581.TXT** (All-About-Your 1581 ROM listing).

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

---

*Routine boundaries and names from `doc/AAY1581.TXT` (ROM-Listing section).*
