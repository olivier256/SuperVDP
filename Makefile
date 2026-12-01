# =========================================================================
# Projet 32X (kit32x) : make → <projet>.32x
#
#   src/sh2/                le jeu et le canvas SH2 (.c, .S)
#   src/m68k/               le jeu 68000 (.c, .s, .S)
#   demo/assets/            images et manifeste (voir tools/bmp2c.c)
#   kit32x/sh2/, kit32x/m68k/ démarrage et support par architecture
#   kit32x/                 outils et types partagés
#   icd_mars.bin            l'ICD 32X de Sega (1040 octets), non fourni
#
# Cibles : make, make clean, make test-host, make test-rom, make test.
# Options : make AUTOPAD=0x48 (manette simulée, octet SACBRLDU : la ROM
#           s'appelle alors <projet>-autopad.32x), TITLE="MON JEU",
#           ROM_SIZE=524288.
#
# GNU make 3.81 suffit (celui de macOS).
# =========================================================================

PROJECT  ?= $(notdir $(CURDIR))
TITLE    ?= $(PROJECT)
# 256 Ko par défaut
ROM_SIZE ?= 262144
ICD      ?= icd_mars.bin
SUPERVDP_ASM ?= 1

KIT   := kit32x
BUILD := build
KIT_SH2 := $(KIT)/sh2
KIT_M68K := $(KIT)/m68k
SRC_SH2 := src/sh2
SRC_M68K := src/m68k

# ---- Outils ----------------------------------------------------------------
# Ceux construits par kit32x/build-cross.sh (dans CROSS) s'ils existent,
# sinon ceux du PATH (m68k-linux-gnu- : paquet Ubuntu). Chemin complet :
# le make de macOS (3.81) ne tient pas compte d'un PATH modifié ici.
CROSS  ?= $(HOME)/opt/cross/bin
SH     ?= $(if $(wildcard $(CROSS)/sh-elf-gcc),$(CROSS)/sh-elf-,sh-elf-)
M68K   ?= $(if $(wildcard $(CROSS)/m68k-elf-as),$(CROSS)/m68k-elf-,$(if \
            $(shell command -v m68k-elf-as 2>/dev/null),m68k-elf-,m68k-linux-gnu-))
M68KCC ?= $(M68K)gcc
HOSTCC ?= cc

# ---- Options de compilation SH2 --------------------------------------------
# -fno-tree-loop-distribute-patterns : gcc ne doit pas remplacer une boucle
# par memcpy/memset (le frame buffer et la palette exigent des accès 16 bits).
CFLAGS  := -m2 -mb -O2 -std=c99 -ffreestanding -fno-builtin \
           -fno-tree-loop-distribute-patterns -Wall -Wextra \
           -DSUPERVDP_ASM=$(SUPERVDP_ASM) \
           -I$(SRC_SH2) -I$(KIT) -I$(KIT_SH2) -I$(BUILD) $(EXTRA_CFLAGS)
ASFLAGS := -m2 -mb -Wa,--isa=sh2 -I$(KIT) -I$(KIT_SH2) -I$(SRC_SH2) -I$(BUILD)
M68KCFLAGS := -m68000 -mpcrel -Os -std=c99 -ffreestanding -fno-builtin \
              -Wall -Wextra -I$(KIT) -I$(KIT_M68K) -I$(SRC_M68K)
M68KASFLAGS := -m68000 -mpcrel -I$(KIT) -I$(KIT_M68K) -I$(SRC_M68K)
LDFLAGS := -m2 -mb -nostdlib -T $(KIT_SH2)/sh2.ld -Wl,-Map,$(BUILD)/sh2.map \
           -Wl,--no-warn-rwx-segments

# ---- Fichiers ---------------------------------------------------------------
ifneq ($(wildcard demo/assets/assets.txt),)
ASSETS_C := $(BUILD)/demo_assets.c
ASSETS_H := $(BUILD)/demo_assets.h
endif

SH2_SRCS := $(wildcard $(SRC_SH2)/*.c)
SH2_ASM_SRCS := $(wildcard $(SRC_SH2)/*.S)
SH2_OBJS := $(BUILD)/sh2/crt0.o \
            $(BUILD)/sh2/libc_fallback.o \
            $(patsubst $(SRC_SH2)/%.c,$(BUILD)/sh2/app/%.o,$(SH2_SRCS)) \
            $(patsubst $(SRC_SH2)/%.S,$(BUILD)/sh2/app/%.o,$(SH2_ASM_SRCS)) \
            $(ASSETS_C:.c=.o)

M68K_APP_SRCS := $(wildcard $(SRC_M68K)/*.c)
M68K_APP_ASM_SRCS := $(wildcard $(SRC_M68K)/*.s)
M68K_APP_CPP_ASM_SRCS := $(wildcard $(SRC_M68K)/*.S)

ifdef AUTOPAD
ROM      := $(PROJECT)-autopad.32x
M68KPADFLAGS := -DAUTOPAD=$(AUTOPAD)
M68K_APP_DIR := $(BUILD)/m68k/app-autopad-$(AUTOPAD)
else
ROM      := $(PROJECT).32x
M68K_APP_DIR := $(BUILD)/m68k/app
endif

M68K_APP_C_OBJS := $(patsubst $(SRC_M68K)/%.c,$(M68K_APP_DIR)/c/%.o,$(M68K_APP_SRCS))
M68K_APP_ASM_OBJS := $(patsubst $(SRC_M68K)/%.s,$(M68K_APP_DIR)/asm/%.o,$(M68K_APP_ASM_SRCS))
M68K_APP_CPP_ASM_OBJS := $(patsubst $(SRC_M68K)/%.S,$(M68K_APP_DIR)/asm-cpp/%.o,$(M68K_APP_CPP_ASM_SRCS))
M68K_APP_OBJS := $(M68K_APP_C_OBJS) $(M68K_APP_ASM_OBJS) $(M68K_APP_CPP_ASM_OBJS)
M68K_KIT_OBJS := $(BUILD)/m68k/genesis.o $(BUILD)/m68k/pad.o
M68K_OBJS := $(BUILD)/m68k/crt0.o $(M68K_KIT_OBJS) $(M68K_APP_OBJS)

.PHONY: all clean test test-host test-rom
all: $(ROM)

# ---- Images -----------------------------------------------------------------
$(BUILD)/bmp2c: tools/bmp2c.c $(SRC_SH2)/assets_types.h
	@mkdir -p $(@D)
	$(HOSTCC) -std=c99 -O2 -I$(SRC_SH2) -o $@ $<

$(BUILD)/demo_assets.c: demo/assets/assets.txt $(wildcard demo/assets/*.bmp) $(BUILD)/bmp2c
	$(BUILD)/bmp2c demo/assets/assets.txt $(BUILD)/demo_assets
$(BUILD)/demo_assets.h: $(BUILD)/demo_assets.c

# ---- SH2 --------------------------------------------------------------------
$(BUILD)/sh2/crt0.o: $(KIT_SH2)/crt0.S
	@mkdir -p $(@D)
	$(SH)gcc $(ASFLAGS) -MMD -MP -c $< -o $@
$(BUILD)/sh2/libc_fallback.o: $(KIT_SH2)/libc_fallback.c $(KIT_SH2)/libc_fallback.h
	@mkdir -p $(@D)
	$(SH)gcc $(CFLAGS) -MMD -MP -c $< -o $@
$(BUILD)/sh2/app/%.o: $(SRC_SH2)/%.c | $(ASSETS_H)
	@mkdir -p $(@D)
	$(SH)gcc $(CFLAGS) -MMD -MP -c $< -o $@
$(BUILD)/sh2/app/%.o: $(SRC_SH2)/%.S | $(ASSETS_H)
	@mkdir -p $(@D)
	$(SH)gcc $(ASFLAGS) -MMD -MP -c $< -o $@
$(BUILD)/demo_assets.o: $(BUILD)/demo_assets.c $(SRC_SH2)/assets_types.h
	$(SH)gcc $(CFLAGS) -c $< -o $@

# ---- 68000 ------------------------------------------------------------------
$(BUILD)/m68k/genesis.o: $(KIT_M68K)/genesis.c
	@mkdir -p $(@D)
	$(M68KCC) $(M68KCFLAGS) $(M68KPADFLAGS) -MMD -MP -c $< -o $@

$(BUILD)/m68k/pad.o: $(KIT_M68K)/pad.s
	@mkdir -p $(@D)
	$(M68K)as -m68000 -I $(KIT) -I $(KIT_M68K) -o $@ $<

$(M68K_APP_DIR)/c/%.o: $(SRC_M68K)/%.c
	@mkdir -p $(@D)
	$(M68KCC) $(M68KCFLAGS) $(M68KPADFLAGS) -MMD -MP -c $< -o $@

$(M68K_APP_DIR)/asm/%.o: $(SRC_M68K)/%.s
	@mkdir -p $(@D)
	$(M68K)as -m68000 -I $(KIT) -I $(KIT_M68K) -I $(SRC_M68K) -o $@ $<

$(M68K_APP_DIR)/asm-cpp/%.o: $(SRC_M68K)/%.S
	@mkdir -p $(@D)
	$(M68KCC) $(M68KASFLAGS) -x assembler-with-cpp -MMD -MP -c $< -o $@

$(BUILD)/sh2.bin: $(SH2_OBJS) $(KIT_SH2)/sh2.ld
	$(SH)gcc $(LDFLAGS) -o $(BUILD)/sh2.elf $(SH2_OBJS) -lgcc
	$(SH)objcopy -O binary -j .vectors -j .text -j .rodata -j .data \
	  $(BUILD)/sh2.elf $@

# ---- 68000 et ROM -----------------------------------------------------------
$(BUILD)/title.inc: Makefile
	@mkdir -p $(@D)
	@printf '        .ascii "%-48.48s"\n        .ascii "%-48.48s"\n' \
	  "$(TITLE)" "$(TITLE)" > $@

# L'image SH2 est copiée par mots longs : taille arrondie à 4 octets.
$(BUILD)/m68k/crt0.o: $(KIT_M68K)/crt0.s $(BUILD)/sh2.bin $(BUILD)/title.inc $(ICD)
	@test "$$(wc -c < $(ICD))" -eq 1040 || \
	  { echo "$(ICD) doit faire 1040 octets (ICD 32X de Sega)" >&2; exit 1; }
	@mkdir -p $(@D)
	@set -e; \
	size=$$(( ($$(wc -c < $(BUILD)/sh2.bin) + 3) / 4 * 4 )); \
	if [ $$((65536 + size)) -gt $(ROM_SIZE) ]; then \
	  echo "Image SH2 trop grande ($$size octets) pour ROM_SIZE" >&2; exit 1; fi; \
	$(M68K)as -m68000 -I $(dir $(ICD)) -I $(BUILD) \
	  --defsym SH2_SIZE=$$size --defsym ROM_SIZE=$(ROM_SIZE) \
	  -o $@ $<

$(ROM): $(BUILD)/sh2.bin $(M68K_OBJS) $(BUILD)/title.inc $(ICD)
	@set -e; set -x; \
	$(M68K)ld -Ttext=0 -e 0 -o $(BUILD)/m68k/rom.elf \
	  $(M68K_OBJS); \
	$(M68K)objcopy -O binary -j .text -j .rodata -j .data \
	  $(BUILD)/m68k/rom.elf $(BUILD)/m68k/rom.bin; \
	md68k_size=$$(wc -c < $(BUILD)/m68k/rom.bin); \
	if [ $$md68k_size -gt 65536 ]; then \
	  echo "Image 68000 trop grande ($$md68k_size octets, maximum 65536)" >&2; exit 1; fi; \
	dd if=/dev/zero bs=1 count=$$((65536 - md68k_size)) \
	  >> $(BUILD)/m68k/rom.bin 2>/dev/null; \
	dd if=/dev/zero bs=1024 count=$$(( $(ROM_SIZE) / 1024 )) 2>/dev/null | \
	  cat $(BUILD)/m68k/rom.bin $(BUILD)/sh2.bin - | head -c $(ROM_SIZE) > $@
	@shasum -a 256 "$@"

# ---- Divers -----------------------------------------------------------------
test-host:
	BUILD=$(BUILD)/host tests/run_tests.sh

test-rom: $(ROM)
	$(KIT)/test/run_rom.sh $(ROM) 300 $(BUILD)/rom

test: test-host test-rom

clean:
	rm -rf $(BUILD) $(PROJECT).32x $(PROJECT)-autopad.32x

-include $(SH2_OBJS:.o=.d) $(BUILD)/m68k/genesis.d \
         $(M68K_APP_C_OBJS:.o=.d) $(M68K_APP_CPP_ASM_OBJS:.o=.d)
