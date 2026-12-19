# Command-line settings passed to make override these build defaults.
# PATCHES=0 copies the input ROM byte for byte.
PATCHES      ?= 1
# FAT12=1 enables U0>M2 and U0>M0. Use the directory cache with RAMBOard.
FAT12        ?= 0
# RAMBOARD=0 targets 8 KiB. RAMBOARD=1 targets 16 KiB. No runtime probing.
RAMBOARD     ?= 1
CACHE        ?= directory
WD1772_FAST  ?= 1
PRECOMP_FIX  ?= 1
