MAKEFLAGS:= $(MAKEFLAGS) -rR

src:=$(wildcard src/*.md)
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


$(dst): dst/%.pdf: bld/%.pdf
	cp $< $@

$(mds): bld/%: src/% 
	cp $< $@

$(pdf): %.pdf: %.tex bin/run-tex
	cd bld && run-tex ../$<

$(tex): %.tex: %.md bin/plea-tex Makefile 
	cd bld && plea-tex ../$<
