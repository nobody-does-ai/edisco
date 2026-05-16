src:=$(wildcard src/*.md)
mds:=$(patsubst src/%,bld/%,$(src))
tex:=$(mds:.md=.tex)
pdf:=$(tex:.tex=.pdf)
dst:=$(patsubst bld/%,dst/%,$(pdf))

export PATH:=$(PWD)/bin:$(PATH)

all: $(dst) #pdf/clusterfuck.pdf
	
#    pdf/clusterfuck.pdf: $(PDF)
#    	pdfunite $(sort $(PDF)) $@


dst/%.pdf: bld/%.pdf
	cpto dst $<

bld/%.md: src/%.md
	cpto bld $<


$(tex) $(mds) $(pdf) $(tex): 

$(tex): bin/plea-tex Makefile 

$(mds): bld/%: src/% 

$(pdf): %.pdf: %.tex 
	cd bld && pdflatex ../$< 2>&1 | tee make.log > /dev/null

$(tex): %.tex: %.md 
	cd bld && plea-tex ../$<  $(ARGS) 2>&1 | tee make.log > /dev/null
