.NOTPARALLEL:
.PHONY: test compile bench uvm synth place clean
test: compile bench
	diff -u reports/results.csv build/results.csv

compile:
	bash bench/compile.sh

bench:
	python3 bench/run.py

uvm:
	bash tb/uvm.sh

synth:
	mkdir -p build
	python3 physical/sweep.py

place: synth
	bash physical/place.sh

clean:
	rm -rf build
