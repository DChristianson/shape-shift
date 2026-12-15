
DEFAULT_TARGET: all

ROMDIR = roms
ROT_DEBUG ?= 0
INCS = $(wildcard _*.asm) $(wildcard include/*.h)
ASMS = shape-shift.asm
SYSTEMS = NTSC PAL60
ROMS = $(foreach ASM, $(ASMS), $(foreach SYSTEM,$(SYSTEMS),$(ROMDIR)/$(ASM:.asm=)_$(SYSTEM).a26))
TIMESTAMP = `date +"%Y%m%d"`
PUBLISHDIR = publish

all: $(PUBLISHDIR) $(ROMDIR) $(ROMS) 

$(PUBLISHDIR):
	mkdir -p $@
	touch $@

$(ROMDIR):
	mkdir -p $@
	touch $@

$(ROMS): $(ASMS) $(INCS)
	$(eval ASM := $(word 2,$(subst _, ,$(subst /, ,$@))))
	$(eval SYSTEM := $(word 2,$(subst ., ,$(subst _, ,$@))))
	dasm $(ASM).asm -Iinclude -p10 -f3 -v4 -o$@ -s$(@:.a26=.sym) -l$(@:.a26=.lst) -MSYSTEM=$(SYSTEM) -MROT_DEBUG=$(ROT_DEBUG) > $(@:.a26=.log)
	cat $(SYSTEM).script > $(@:.a26=.script)
	cp $@ $(PUBLISHDIR)/$(ASM)_$(SYSTEM)_$(TIMESTAMP).a26

.PHONY: clean
clean:
	rm $(ROMDIR)/*

# the play site (site/): the ROMs and the Stellerator embedded emulator
# (6502.ts), pinned to a release and checked against its hash
SITEDIR = site
STELLERATOR_VERSION = 1.1.2
STELLERATOR_SHA256 = c9d423154665ac3ef3d290c6bb529e486875a2ce4cff44989992d573a8f6aa51
STELLERATOR_DIR = $(SITEDIR)/stellerator

.PHONY: site
site: all $(STELLERATOR_DIR)/stellerator.js
	mkdir -p $(SITEDIR)/roms
	cp $(ROMS) $(SITEDIR)/roms/

$(STELLERATOR_DIR)/stellerator.js:
	mkdir -p $(STELLERATOR_DIR)
	curl -fsSL -o $(STELLERATOR_DIR)/stellerator-embedded.zip https://github.com/6502ts/6502.ts/releases/download/$(STELLERATOR_VERSION)/stellerator-embedded.zip
	echo "$(STELLERATOR_SHA256)  $(STELLERATOR_DIR)/stellerator-embedded.zip" | shasum -a 256 -c -
	unzip -oq $(STELLERATOR_DIR)/stellerator-embedded.zip -d $(STELLERATOR_DIR)
	rm $(STELLERATOR_DIR)/stellerator-embedded.zip
