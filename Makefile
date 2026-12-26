# Select your assembler:
Z80_ASSEMBLER?=pasmo
#Z80_ASSEMBLER?=z80-as
#Z80_ASSEMBLER?=sjasm
#Z80_ASSEMBLER?=tniasm
#Z80_ASSEMBLER?=zds

PACKAGE_NAME:=cbios
VERSION:=$(shell cat version.txt)
PACKAGE_FULL:=$(PACKAGE_NAME)-$(VERSION)a

# Select the target: empty for the standard C-BIOS, xrx for the XRX board,
# xrxram for the XRX board with the BIOS in SRAM (tools/ram_boot), xm for the
# same in the Z380's Extended mode.
TARGET?=
ifneq ($(filter xrx xrxram xm,$(TARGET)),)
OUT:=derived/$(TARGET)
OPTIONS:=TARGET_XRX: equ YES
else
OUT:=derived
OPTIONS:=TARGET_XRX: equ NO
endif
RAM_BUILD:=$(if $(filter xrxram xm,$(TARGET)),YES,NO)
XM_BUILD:=$(if $(filter xm,$(TARGET)),YES,NO)
OPTIONS_FILE:=derived/asm/options.asm

TITLE:="C-BIOS $(VERSION)      cbios.sf.net"
VERSION_FILE:=derived/asm/version.asm

ROMS:=main_msx1 main_msx1_eu main_msx1_jp main_msx1_br \
	main_msx2 main_msx2_eu main_msx2_jp main_msx2_br main_msx2+ \
	main_msx2+_eu main_msx2+_jp main_msx2+_br sub logo_msx1 logo_msx2 \
	logo_msx2+ music disk basic
ifeq ($(TARGET),xrx)
# The board has a V9958, and cannot map the logo ROM.
ROMS:=main_msx2+ main_msx2+_eu main_msx2+_jp main_msx2+_br sub music disk basic
endif
ifneq ($(filter xrxram xm,$(TARGET)),)
ROMS:=main_msx2+ sub
endif
ROMS_FULLPATH:=$(ROMS:%=$(OUT)/bin/cbios_%.rom)

# If needed override location of pasmo.
PASMO=pasmo

# If needed override location of ZDS command line tools.
ZDS_BIN?=C:/Program Files (x86)/ZiLOG/ZDS_3.68/bin
ZMA?=$(ZDS_BIN)/zma.exe
ZLD?=$(ZDS_BIN)/Zld.exe
ZDS_ASMDIR=derived/zdsasm
ZDS_PREPROCESSED:=$(patsubst src/%.asm,$(ZDS_ASMDIR)/%.asm,$(wildcard src/*.asm src/*/*.asm))

# Mark all logical targets as such.
.PHONY: all dist clean list_stub

all: $(ROMS_FULLPATH)

ifeq ($(Z80_ASSEMBLER),sjasm)
# Workaround for SjASM producing output file even if assembly failed.
.DELETE_ON_ERROR: $(ROMS_FULLPATH)
endif

ifeq ($(Z80_ASSEMBLER),z80-as)
# Z80-as can only place code into relocatable sections, we preprocess the sections and use
# z80-ld to produce the final .rom files
ASMDIR=derived/asm
SEDSCR = -e 's/ds[ \t]\+\(\$$[0-9a-fA-F]\+[ \t]*-[ \t]*\$$\)/ds\tABS0+\1/' \
	-e 's/[ \t]\+org[ \t]\+\(\$$[0-9a-fA-F]\+\|[0-9]\+\)/\
	;\0\nABS0: equ \$$-\1\n;;;-Ttext \1 --entry \1/'  \
	-e 's:\.\./derived/asm/::'
else
ASMDIR=src
endif

$(VERSION_FILE): version.txt
	@echo "Creating: $@"
	@mkdir -p $(@D)
	@echo '  db $(TITLE)' > $@

# Written on every run, but it only changes (and rebuilds the ROMs) with the target.
$(shell mkdir -p derived/asm ; printf '%s\nRAM_BUILD: equ $(RAM_BUILD)\nXM_BUILD: equ $(XM_BUILD)\n' '$(OPTIONS)' > $(OPTIONS_FILE).new ; \
	cmp -s $(OPTIONS_FILE).new $(OPTIONS_FILE) || cp $(OPTIONS_FILE).new $(OPTIONS_FILE) ; rm -f $(OPTIONS_FILE).new)

$(ROMS_FULLPATH): $(OUT)/bin/cbios_%.rom: vdep/%.asm
	@echo "Assembling: $(<:vdep/%=$(ASMDIR)/%)"
	@mkdir -p $(@D)
	@mkdir -p $(OUT)/lst
ifeq ($(Z80_ASSEMBLER),sjasm)
	@sjasm -iderived/asm -l $(<:vdep/%=src/%) $@ $(@:$(OUT)/bin/%.rom=$(OUT)/lst/%.lst)
endif
ifeq ($(Z80_ASSEMBLER),pasmo)
	@$(PASMO) -I src -I derived/asm $(<:vdep/%=src/%) \
		$@ $(@:$(OUT)/bin/%.rom=$(OUT)/lst/%.lst)
endif
ifeq ($(Z80_ASSEMBLER),tniasm)
	@cd src && tniasm ../tools/tniasm-compat $(<:vdep/%=%) ../$@ $(@:$(OUT)/bin/%.rom=$(OUT)/lst/%.sym)
endif
ifeq ($(Z80_ASSEMBLER),z80-as)
	@mkdir -p $(OUT)/obj
	@z80-as -I derived/asm -I src $(<:vdep/%=$(ASMDIR)/%) -Wall \
		-o $(@:$(OUT)/bin/%.rom=$(OUT)/obj/%.o) \
		-as=$(@:$(OUT)/bin/%.rom=$(OUT)/lst/%.lst)
	@z80-ld -n --oformat binary $(@:$(OUT)/bin/%.rom=$(OUT)/obj/%.o) `\
		grep "^;;;-Ttext" $(<:vdep/%=$(ASMDIR)/%) | \
		sed -e "s/;//g" -e 's/\\$$/0x/g'` -o $@
endif
ifeq ($(Z80_ASSEMBLER),zds)
	@mkdir -p $(ZDS_ASMDIR)
	@mkdir -p $(OUT)/obj
	@mkdir -p $(OUT)/hex
	@"$(ZMA)" -pZ380 -I$(ZDS_ASMDIR) -Isrc -Iderived/asm \
		-l$(@:$(OUT)/bin/%.rom=$(OUT)/lst/%.lst) \
		-o$(@:$(OUT)/bin/%.rom=$(OUT)/obj/%.o) $(<:vdep/%=$(ZDS_ASMDIR)/%)
	@grep -q "ZMA-E" $(@:$(OUT)/bin/%.rom=$(OUT)/lst/%.lst) && exit 1 || true
	@"$(ZLD)" -A -a -o $(@:$(OUT)/bin/%.rom=$(OUT)/hex/%.hex) \
		$(@:$(OUT)/bin/%.rom=$(OUT)/obj/%.o)
	@ZDS_BASE=0x4000 ; ZDS_SIZE=16384 ; \
	if echo "$*" | grep -q '^main_' ; then ZDS_BASE=0 ; ZDS_SIZE=32768 ; fi ; \
	if echo "$*" | grep -q '^logo_' ; then ZDS_BASE=0x8000 ; fi ; \
	if [ "$*" = "sub" ] ; then ZDS_BASE=0 ; fi ; \
	python tools/intelhex_to_bin.py \
		--base $$ZDS_BASE --size $$ZDS_SIZE \
		$(@:$(OUT)/bin/%.rom=$(OUT)/hex/%.hex) $@
endif

ifeq ($(Z80_ASSEMBLER),zds)
$(ROMS_FULLPATH): $(ZDS_PREPROCESSED)
endif

ifeq ($(filter clean,$(MAKECMDGOALS)),)

# Include main dependency files.
-include $(ROMS:%=derived/dep/%.dep)

GENERATED_FILES:=$(VERSION_FILE) $(OPTIONS_FILE)
GENERATED_DEPS:=$(GENERATED_FILES:derived/asm/%.asm=derived/dep/%.dep)

# Note: The dependency generation code is here twice.
#       That's not great, but the alternatives are worse.

$(GENERATED_DEPS): derived/dep/%.dep: derived/asm/%.asm
	@echo "Depending: $<"
	@mkdir -p $(@D)
	@echo "INCLUDES:=" > $@
	@sed -n '/include/s/^[\t ]*include[\t ]*"\(\.\.\/derived\/asm\/\)\{0,1\}\(.*\)".*$$/INCLUDES+=\2/p' \
		< $< >> $@
	@echo "INCBINS:=" >> $@
	@sed -n '/incbin/s/^[\t ]*incbin[\t ]*"\(\.\.\/derived\/asm\/\)\{0,1\}\(.*\)".*$$/INCBINS+=\2/p' \
		< $< >> $@
	@echo ".SECONDARY: $(<:derived/asm/%=vdep/%)" >> $@
	@echo "$(<:derived/asm/%=vdep/%): $<" >> $@
	@echo "$(<:derived/asm/%=vdep/%): \$$(INCLUDES:%=vdep/%) \$$(INCBINS:%=src/%)" >> $@
	@echo "ifneq (\$$(INCLUDES),)" >> $@
	@echo "-include \$$(INCLUDES:%.asm=derived/dep/%.dep)" >> $@
	@echo "endif" >> $@

derived/dep/%.dep: src/%.asm
	@echo "Depending: $<"
	@mkdir -p $(@D)
	@echo "INCLUDES:=" > $@
	@sed -n '/include/s/^[\t ]*include[\t ]*"\(\.\.\/derived\/asm\/\)\{0,1\}\(.*\)".*$$/INCLUDES+=\2/p' \
		< $< >> $@
	@echo "INCBINS:=" >> $@
	@sed -n '/incbin/s/^[\t ]*incbin[\t ]*"\(\.\.\/derived\/asm\/\)\{0,1\}\(.*\)".*$$/INCBINS+=\2/p' \
		< $< >> $@
	@echo ".SECONDARY: $(<:src/%=vdep/%)" >> $@
	@echo "$(<:src/%=vdep/%): $(<:src/%=$(ASMDIR)/%)" >> $@
	@echo "$(<:src/%=vdep/%): \$$(INCLUDES:%=vdep/%) \$$(INCBINS:%=src/%)" >> $@
	@echo "ifneq (\$$(INCLUDES),)" >> $@
	@echo "-include \$$(INCLUDES:%.asm=derived/dep/%.dep)" >> $@
	@echo "endif" >> $@
else
# Clean build -> treat all dependencies as outdated.
.PHONY: $(ROMS:%=vdep/%.asm)
endif

ifneq ($(ASMDIR),src)
$(ASMDIR)/%.asm: src/%.asm
	@echo "Preprocessing: $<"
	@mkdir -p $(@D)
	@sed $(SEDSCR) \
		< $< > $@
endif

ifeq ($(Z80_ASSEMBLER),zds)
$(ZDS_ASMDIR)/%.asm: src/%.asm
	@echo "Preprocessing: $<"
	@powershell -NoProfile -ExecutionPolicy Bypass \
		-File tools/preprocess_zds.ps1 \
		-SourceDir src \
		-OutputDir $(ZDS_ASMDIR) \
		-VersionFile version.txt
endif

clean:
	@rm -rf derived

dist: all
	@rm -rf derived/dist
	@mkdir -p derived/dist/$(PACKAGE_FULL)
	@cp Makefile version.txt *.bat derived/dist/$(PACKAGE_FULL)
	@cp -R configs doc src tools derived/dist/$(PACKAGE_FULL)
	@SCRIPT=derived/dist/inject_sha1.sed \
		&& shasum -a1 $(ROMS_FULLPATH) | sed -nf tools/subst_sha1.sed > $$SCRIPT \
		&& sed -i'~' -f $$SCRIPT \
			derived/dist/$(PACKAGE_FULL)/configs/openMSX/*.xml \
		&& rm $$SCRIPT derived/dist/$(PACKAGE_FULL)/configs/openMSX/*~
	@mkdir -p derived/dist/$(PACKAGE_FULL)/roms
	@cp $(ROMS_FULLPATH) derived/dist/$(PACKAGE_FULL)/roms
	@cd derived/dist ; zip -9 -X -D -r $(PACKAGE_FULL).zip $(PACKAGE_FULL)

list_stub:
	cd src && grep -n _text *.asm | grep ',0$$' | awk '{print $$1}' | sed -e 's/_text://'
