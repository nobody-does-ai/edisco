MAKEFLAGS:= $(MAKEFLAGS) -rR

mds:=$(wildcard *.md)
tex:=$(mds:.md=.tex)
pdf:=$(mds:.md=.pdf)

export PATH:=$(shell cd ../bin && pwd):$(PATH)
define show
$(foreach w,$($1),$(warning $w))
endef
$(call show,$(dst))

all: $(pdf)
	
#    pdf/clusterfuck.pdf: $(PDF)
#    	pdfunite $(sort $(PDF)) $@


dst bld:
	$(if $(wildcard $@),,mkdir -p $@)

$(pdf): %.pdf: %.tex ../bin/run-tex
	@rm -f $@
	run-tex $<

$(tex): %.tex: %.md ../bin/plea-tex
	@rm -f $@
	plea-tex $<
