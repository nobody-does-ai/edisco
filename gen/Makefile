src:=$(wildcard src/*.md)
mds:=$(patsubst src/%,dst/%,$(src))
tex:=$(mds:.md=.tex)
pdf:=$(tex:.tex=.pdf)

export PATH:=$(PWD)/bin:$(PATH)

all: $(pdf) #pdf/clusterfuck.pdf
	mv 0* dst
#    pdf/clusterfuck.pdf: $(PDF)
#    	pdfunite $(sort $(PDF)) $@

#    pdf/%: %
#    	@mkdir -p pdf
#    	ln -f $< $@

prep:
	cd dst && ln -sf ../src/*

$(tex): bin/plea-tex Makefile

$(mds): dst/%: src/%
	mkdir -p dst
	cp $< $@

$(pdf): %.pdf: %.tex
	pdflatex $< >$@.log 2>&1 < /dev/null

$(tex): %.tex: %.md
	mkdir -p dst
	plea-tex $< < /dev/null $(ARGS) >$@.log 2>&1
	ln -sf $@ $@.txt
