# Makefile for 1581 RAMBOard FirstBank project
# Same structure as 1551-RAMBOard-FirstBank and 1541-RAMBOard-FirstBank

# Configuration
KICKASS_JAR = tools/KickAss.jar
ASM_FILE = rampatch.asm
OUTPUT = rampatch.prg
LOG_FILE = rampatch.log
ROM_DIR = rom
ROM_FILE = $(ROM_DIR)/1581-rom.318045-02.bin
ROM_URL = https://www.zimmers.net/anonftp/pub/cbm/firmware/drives/new/1581/1581-rom.318045-02.bin
JIFFY_ROM = $(ROM_DIR)/JiffyDOS_1581.bin
LIB_DIR = lib

# Patched ROM files (32K each)
PATCHED_ROM = 1581-318045-02-patched.bin
PATCHED_JIFFY = JiffyDOS_1581-patched.bin

# Default target
all: $(OUTPUT) $(PATCHED_ROM)

# Main build target (PRG for VICE symbols / debugging)
$(OUTPUT): $(ASM_FILE) $(KICKASS_JAR) $(ROM_FILE)
	@echo "Building $(OUTPUT)..."
	java -jar $(KICKASS_JAR) $(ASM_FILE) -log $(LOG_FILE) -o $(OUTPUT) -vicesymbols -showmem -afo -symbolfiledir . -libdir $(LIB_DIR)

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

# Clean build artifacts
clean:
	rm -f $(OUTPUT) $(LOG_FILE) rampatch.sym rampatch.vs $(PATCHED_ROM) $(PATCHED_JIFFY) $(ASM_FILE).jiffy.tmp
	@echo "Cleaned build artifacts"

distclean: clean
	@echo "Cleaned all build artifacts"

# Target to build the patched 32K ROM
$(PATCHED_ROM): $(ASM_FILE) $(KICKASS_JAR) $(ROM_FILE)
	@echo "Building patched 32K ROM $(PATCHED_ROM)..."
	java -jar $(KICKASS_JAR) $(ASM_FILE) -log $(LOG_FILE) -vicesymbols -showmem -afo -symbolfiledir . -libdir $(LIB_DIR)

# Build patched JiffyDOS ROM (requires rom/JiffyDOS_1581.bin which is not redistributable)
jiffy: $(PATCHED_JIFFY)

$(PATCHED_JIFFY): $(ASM_FILE) $(KICKASS_JAR) $(JIFFY_ROM)
	@echo "Building patched JiffyDOS ROM $(PATCHED_JIFFY)..."
	@sed 's|^#define ROM1581_318045_02|// #define ROM1581_318045_02|;s|^// #define ROM1581_JIFFYDOS|#define ROM1581_JIFFYDOS|' $(ASM_FILE) > $(ASM_FILE).jiffy.tmp
	java -jar $(KICKASS_JAR) $(ASM_FILE).jiffy.tmp -log $(LOG_FILE) -vicesymbols -showmem -afo -symbolfiledir . -libdir $(LIB_DIR)
	@rm -f $(ASM_FILE).jiffy.tmp

# Run x64sc with patched JiffyDOS 1581 ROM, RAM expansion
run-jiffy: $(PATCHED_JIFFY) vice-setup test.d81
	@echo "Starting VICE x64sc with patched JiffyDOS 1581 ROM, drive8ram2000, test.d81 (no autostart)..."
	@ROM_PATH="$$(pwd)/$(PATCHED_JIFFY)" && \
	export DISPLAY=$${DISPLAY:-:0} && \
	$(VICE_BINARY) -directory $(VICE_DATA) -dos1581 "$$ROM_PATH" -drive8ram2000 -sounddev dummy test.d81

# VICE configuration (1581 is used with C64/C128; use x64sc)
VICE_DIR = vice
VICE_SRC = $(VICE_DIR)/vice
VICE_BINARY = $(VICE_SRC)/src/x64sc
VICE_DATA = $(VICE_SRC)/data
VICE_HOME = $(HOME)/.local/share/vice
VICE_STATE = $(HOME)/.local/state/vice

# Build VICE from tree (run once; applies vice-1581-ram-expansion.patch if needed)
vice-build:
	@echo "Building VICE (see vice/BUILD-WSL2-GTK.md for deps)..."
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
	$(VICE_BINARY) -directory $(VICE_DATA) -dos1581 "$$ROM_PATH" -drive8ram2000 -sounddev dummy test.d81

.PHONY: all clean distclean vice-build vice-setup x64 test run jiffy run-jiffy
