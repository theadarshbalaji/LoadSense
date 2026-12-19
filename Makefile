# Simulate the LoadSense RTL with Icarus Verilog (sudo apt install iverilog)
RTL := $(wildcard Verilog/Design/*.v)
SIM := build/loadsense_sim

.PHONY: sim waves clean
sim: $(RTL) Verilog/Simulation/tb_loadsense_selfcheck.v
	@mkdir -p build
	iverilog -g2005 -Wall -o $(SIM) Verilog/Simulation/tb_loadsense_selfcheck.v $(RTL)
	cd build && vvp -n loadsense_sim

waves: sim
	gtkwave build/loadsense.vcd

clean:
	rm -rf build
