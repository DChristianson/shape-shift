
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

# the play site (site/): the ROMs, and the playtest page's study file (the
# RAM fields it logs and the shapes it serves, from the NTSC symbols and the
# library). Stellerator (6502.ts) is vendored in site/vendor/6502ts: the
# fork's frame-tagged-ram build, which gives the page RAM (see its README)
SITEDIR = site

.PHONY: site playtest
site: all
	mkdir -p $(SITEDIR)/roms
	cp $(ROMS) $(SITEDIR)/roms/
	python3 scripts/playtest/build_study.py $(ROMDIR)/shape-shift_NTSC.sym _shapes.asm $(SITEDIR)/playtest/study.json

playtest: site
