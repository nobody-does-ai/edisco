all:
	./bin/ppdf-ppdf

clean:
	tarup tsv pdf png
	mkdir -p arc
	mv tsv.tgz arc/$$(serdate)-tsv.tgz
	mv pdf.tgz arc/$$(serdate)-pdf.tgz
	mv png.tgz arc/$$(serdate)-png.tgz
