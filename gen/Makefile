MAKEFLAGS:= $(MAKEFLAGS) -rR

src:=$(wildcard src/*.md)
inc:=$(wildcard src/captions/*.md)
mds:=$(patsubst src/%,bld/%,$(src))
tex:=$(mds:.md=.tex)
pdf:=$(tex:.tex=.pdf)
dst:=$(patsubst bld/%,dst/%,$(pdf))

export PATH:=$(PWD)/bin:$(PATH)
define show
$(foreach w,$($1),$(warning $w))
endef
$(call show,$(dst))

all: $(dst)
	
#    pdf/clusterfuck.pdf: $(PDF)
#    	pdfunite $(sort $(PDF)) $@


$(dst): dst/%.pdf: bld/%.pdf $(if $(wildcard dst),,dst)
	cp $< $@

dst bld:
	$(if $(wildcard $@),,mkdir -p $@)

$(mds): bld/%: src/% $(inc) $(if $(wildcard bld),,bld)
	cp $< $@

run-bld: $(mds)
	make -C bld $(notdir $(pdf))

$(pdf): run-bld

clean:
	rm -f bld/*.* dst/*
#    $(pdf): %.pdf: %.tex bin/run-tex
#    	rm -f $@
#    	cd bld && run-tex ../$<
#    
#    $(tex): %.tex: %.md bin/plea-tex Makefile 
#    	rm -f $@
#    	cd bld && plea-tex ../$<
