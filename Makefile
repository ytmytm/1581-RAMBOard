# Makefile for 1581 RAMBOard FirstBank project
# Same structure as 1551-RAMBOard-FirstBank and 1541-RAMBOard-FirstBank

# Configuration
KICKASS_JAR = tools/KickAss.jar
ASM_FILE = rampatch.asm
LOG_FILE = rampatch.log
ROM_DIR = rom
ROM_FILE = $(ROM_DIR)/1581-rom.318045-02.bin
ROM_URL = https://www.zimmers.net/anonftp/pub/cbm/firmware/drives/new/1581/1581-rom.318045-02.bin
JIFFY_ROM = $(ROM_DIR)/JiffyDOS_1581.bin

# Keep the default output in the project root for the existing VICE tests.
CACHE ?= directory
ifeq ($(CACHE),directory)
OUT = .
else ifeq ($(CACHE),cylinder)
CACHE_FLAGS = -define CYLINDER_ONLY
OUT = build/cylinder
else ifeq ($(CACHE),combined)
CACHE_FLAGS = -define FULL_CYLINDER
OUT = build/combined
else
$(error CACHE must be directory, cylinder or combined)
endif

PATCHED_ROM = $(OUT)/1581-318045-02-patched.bin
PATCHED_JIFFY = $(OUT)/JiffyDOS_1581-patched.bin

all: $(PATCHED_ROM)

# Download ROM file if it doesn't exist
$(ROM_FILE):
	@echo "Downloading 1581 ROM from $(ROM_URL)..."
	@mkdir -p $(ROM_DIR)
	@if command -v curl >/dev/null 2>&1; then \
		curl -L -o $(ROM_FILE) $(ROM_URL); \
	elif command -v wget >/dev/null 2>&1; then \
		wget -O $(ROM_FILE) $(ROM_URL); \
	else \
		echo "Error: Neither curl nor wget found. Please download $(ROM_FILE) manually from $(ROM_URL)"; \
		exit 1; \
	fi
	@if [ ! -f $(ROM_FILE) ]; then \
		echo "Error: Failed to download $(ROM_FILE)"; \
		exit 1; \
	fi

# Ensure KickAss jar exists
$(KICKASS_JAR):
	@if [ ! -f $(KICKASS_JAR) ]; then \
		echo "Error: $(KICKASS_JAR) not found. Place KickAss.jar in tools/ (see 1551/1541-RAMBOard-FirstBank or https://theweb.dk/KickAssembler/)"; \
		exit 1; \
	fi

clean:
	rm -f $(PATCHED_ROM) $(PATCHED_JIFFY) $(OUT)/rampatch.sym $(OUT)/rampatch.vs $(OUT)/$(LOG_FILE)

distclean: clean

$(PATCHED_ROM): Makefile $(ASM_FILE) $(KICKASS_JAR) $(ROM_FILE)
	@mkdir -p $(OUT)
	java -jar $(KICKASS_JAR) $(ASM_FILE) $(CACHE_FLAGS) -odir $(abspath $(OUT)) -vicesymbols

jiffy: $(PATCHED_JIFFY)

$(PATCHED_JIFFY): Makefile $(ASM_FILE) $(KICKASS_JAR) $(JIFFY_ROM)
	@mkdir -p $(OUT)
	java -jar $(KICKASS_JAR) $(ASM_FILE) -define ROM1581_JIFFYDOS $(CACHE_FLAGS) -odir $(abspath $(OUT)) -vicesymbols

# Run x64sc with patched JiffyDOS 1581 ROM, RAM expansion
run-jiffy: $(PATCHED_JIFFY) vice-setup test.d81
	@echo "Starting VICE x64sc with patched JiffyDOS 1581 ROM, drive8ram2000, test.d81 (no autostart)..."
	@ROM_PATH="$$(pwd)/$(PATCHED_JIFFY)" && \
	export DISPLAY=$${DISPLAY:-:0} && \
	$(VICE_BINARY) -directory $(VICE_DATA) -dos1581 "$$ROM_PATH" -drive8type 1581 -drive8truedrive -drive8ram2000 -sounddev dummy -8 test.d81

# VICE configuration (1581 is used with C64/C128; use x64sc)
VICE_DIR = vice
VICE_SRC = $(VICE_DIR)/vice
VICE_BINARY = $(VICE_SRC)/src/x64sc
VICE_DATA = $(VICE_SRC)/data
VICE_HOME = $(HOME)/.local/share/vice
VICE_STATE = $(HOME)/.local/state/vice

# Build VICE from tree (apply vice-1581-ram-expansion.patch first)
vice-build:
	@echo "Building patched VICE..."
	./build-vice.sh

# Setup VICE directories and copy data so x64sc finds ROMs
vice-setup: $(VICE_BINARY)
	@echo "Setting up VICE x64sc for 1581 testing..."
	@mkdir -p $(VICE_HOME) $(VICE_STATE)
	@if [ -d "$(VICE_DATA)/C64" ]; then \
		mkdir -p $(VICE_HOME)/C64; \
		cp -n $(VICE_DATA)/C64/*.bin $(VICE_HOME)/C64/ 2>/dev/null || true; \
		cp -n $(VICE_DATA)/C64/*.vkm $(VICE_HOME)/C64/ 2>/dev/null || true; \
		cp -n $(VICE_DATA)/C64/*.vpl $(VICE_HOME)/C64/ 2>/dev/null || true; \
		echo "VICE C64 data copied to $(VICE_HOME)/C64/"; \
	fi
	@echo "VICE setup complete!"

# Run x64sc emulator (C64 with 1581 as drive 8)
x64: vice-setup
	@echo "Starting VICE x64sc..."
	@export DISPLAY=$${DISPLAY:-:0} && $(VICE_BINARY) -directory $(VICE_DATA)

# Run x64sc with patched 1581 ROM, RAM expansion
run: $(PATCHED_ROM) vice-setup test.d81
	@echo "Starting VICE x64sc with patched 1581 ROM, drive8ram2000, test.d81 (no autostart)..."
	@ROM_PATH="$$(pwd)/$(PATCHED_ROM)" && \
	export DISPLAY=$${DISPLAY:-:0} && \
	$(VICE_BINARY) -directory $(VICE_DATA) -dos1581 "$$ROM_PATH" -drive8type 1581 -drive8truedrive -drive8ram2000 -sounddev dummy -8 test.d81

.PHONY: all clean distclean vice-build vice-setup x64 test run jiffy run-jiffy
