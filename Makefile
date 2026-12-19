.DEFAULT_GOAL := all
.PHONY: help all jiffy run run-jiffy x64 vice-build vice-setup test test-fat12 clean distclean

include config.mk
ifneq ($(filter-out 0 1,$(PATCHES) $(FAT12) $(RAMBOARD)),)
$(error PATCHES, FAT12 and RAMBOARD must be 0 or 1)
endif
KICKASS_JAR ?= tools/KickAss.jar
DISK ?= tests/fixtures/test.d81
WD177X ?= 1770
J1 ?= -1

ifeq ($(RAMBOARD),0)
OUT := build/stock-ram
CACHE_FLAGS := -define NO_RAMBOARD
else ifeq ($(CACHE),directory)
OUT := build/directory
else ifeq ($(CACHE),cylinder)
OUT := build/cylinder
CACHE_FLAGS := -define CYLINDER_ONLY
else ifeq ($(CACHE),combined)
OUT := build/combined
CACHE_FLAGS := -define FULL_CYLINDER
else
$(error CACHE must be directory, cylinder or combined)
endif

ifeq ($(WD1772_FAST),0)
OUT := $(OUT)/stock-step
STEP_FLAGS := -define STOCK_STEP_RATE
else ifneq ($(WD1772_FAST),1)
$(error WD1772_FAST must be 0 or 1)
endif

ifeq ($(PRECOMP_FIX),0)
OUT := $(OUT)/stock-precomp
PRECOMP_FLAGS := -define STOCK_PRECOMP
else ifneq ($(PRECOMP_FIX),1)
$(error PRECOMP_FIX must be 0 or 1)
endif

ifeq ($(FAT12),1)
OUT := $(OUT)/fat12
CACHE_FLAGS += -define FAT12
endif
ifeq ($(PATCHES),0)
OUT := build/unmodified
CACHE_FLAGS := -define UNMODIFIED
endif

STOCK := rom/1581-rom.318045-02.bin
JIFFY := rom/JiffyDOS_1581.bin
PATCHED := $(OUT)/1581-318045-02-patched.bin
PATCHED_JIFFY := $(OUT)/JiffyDOS_1581-patched.bin
SOURCES := Makefile config.mk rampatch.asm fat12.asm $(KICKASS_JAR)

VICE_SRC := vice/vice
X64 := $(VICE_SRC)/src/x64sc
VICE_DATA := $(abspath $(VICE_SRC)/data)
DRIVE_FLAGS := -drive8type 1581 -drive8truedrive $(if $(filter 0,$(RAMBOARD)),+,-)drive8ram2000 -drive8wd177x $(WD177X) -drive8j1 $(J1)

help: ## Show targets, build options and examples.
	@printf '1581 RAMBOard — build and test the drive ROM\n\nTargets:\n'
	@awk -F ':.*## ' '/^[a-z][a-z0-9-]*:.*## / {printf "  %-13s %s\n", $$1, $$2}' $(firstword $(MAKEFILE_LIST))
	@printf '\nOptions:\n  PATCHES       0 copies the unmodified ROM, 1 enables patches (default)\n  FAT12         1 adds PC DD 720 KiB mode, 0 disables it (default)\n  RAMBOARD      0 for 8 KiB, 1 for 16 KiB (default)\n  CACHE         directory (default), cylinder or combined\n  WD1772_FAST   1 (default) for 3 ms with J1 open, 0 for original rates\n  PRECOMP_FIX   1 (default) for precompensation from cylinder 43, 0 for original behavior\n  WD177X        VICE 1581 controller: 1770 (default) or 1772\n  J1            VICE 1581 jumper: -1 auto (default), 0 open, 1 closed\n  DISK          D81 or PC IMG image for run targets (default: tests/fixtures/test.d81)\n  KICKASS_JAR   KickAssembler JAR for ROM builds (default: tools/KickAss.jar)\n\nExamples:\n  make\n  make FAT12=1 RAMBOARD=0\n  make jiffy CACHE=combined\n  make run CACHE=cylinder DISK=mydisk.d81\n'

all: $(PATCHED) ## Build the Commodore DOS ROM (default target).
jiffy: $(PATCHED_JIFFY) ## Build from your own rom/JiffyDOS_1581.bin.

$(PATCHED): $(STOCK)
$(PATCHED_JIFFY): $(JIFFY)
$(PATCHED_JIFFY): ROM_FLAGS := -define ROM1581_JIFFYDOS
$(PATCHED) $(PATCHED_JIFFY): $(SOURCES)
	@mkdir -p "$(@D)"
	java -jar "$(KICKASS_JAR)" rampatch.asm $(ROM_FLAGS) $(CACHE_FLAGS) $(STEP_FLAGS) $(PRECOMP_FLAGS) -odir "$(abspath $(@D))" -vicesymbols

$(KICKASS_JAR):
	@echo "Missing KickAssembler: place KickAss.jar at $@ or set KICKASS_JAR." >&2
	@exit 1

$(JIFFY):
	@echo "Supply your own JiffyDOS 1581 drive ROM at $@." >&2
	@exit 1

$(STOCK):
	curl --fail --location --output "$@.tmp" "https://www.zimmers.net/anonftp/pub/cbm/firmware/drives/new/1581/1581-rom.318045-02.bin"
	mv "$@.tmp" "$@"

vice-build: vice-1581-ram-expansion.patch ## Build VICE in the patched checkout (see README).
	git -C vice apply --reverse --check "$(abspath $<)"
	cd $(VICE_SRC) && { test -f configure || ./autogen.sh; }
	cd $(VICE_SRC) && { test -f Makefile || ./configure --enable-gtk3ui --disable-pdf-docs; }
	$(MAKE) -C $(VICE_SRC)

vice-setup: ## Check the local VICE executable and data directory.
	@test -x "$(X64)" && test -d "$(VICE_DATA)/C64" || { echo 'Build the patched VICE checkout first (see README).' >&2; exit 1; }

x64: vice-setup ## Start the local C64 emulator.
	$(X64) -directory "$(VICE_DATA)"

run: RUN_ROM := $(PATCHED)
run-jiffy: RUN_ROM := $(PATCHED_JIFFY)
run: $(PATCHED) ## Start VICE with the patched Commodore ROM and DISK.
run-jiffy: $(PATCHED_JIFFY) ## Start VICE with the patched JiffyDOS ROM and DISK.
run run-jiffy: vice-setup
	@test -f "$(DISK)" || { echo 'Set DISK to an existing disk image.' >&2; exit 1; }
	$(X64) -directory "$(VICE_DATA)" $(DRIVE_FLAGS) -dos1581 "$(abspath $(RUN_ROM))" -sounddev dummy -8 "$(DISK)"

test-fat12: vice-setup ## Test both FAT12 RAM variants on disposable images.
	git -C vice apply --reverse --check "$(abspath vice-1581-pc720.patch)"
	python3 tests/fat12.py
ifneq ($(wildcard $(JIFFY)),)
	python3 tests/fat12.py jiffy
endif

test: vice-setup ## Run VICE regression tests, including JiffyDOS when available.
	tests/read-bench.sh
ifneq ($(wildcard $(JIFFY)),)
	tests/read-bench.sh jiffy
	tests/jiffy-irq.sh
endif

clean: ## Remove generated ROMs and assembler output for the selected CACHE.
	$(RM) "$(PATCHED)" "$(PATCHED_JIFFY)" "$(OUT)/rampatch.sym" "$(OUT)/rampatch.vs" "$(OUT)/rampatch.log"

distclean: ## Clean generated output for all three cache modes.
	@for mode in directory cylinder combined; do \
		for fast in 0 1; do for precomp in 0 1; do \
			$(MAKE) --no-print-directory clean CACHE=$$mode WD1772_FAST=$$fast PRECOMP_FIX=$$precomp || exit 1; \
		done; done; \
	done
