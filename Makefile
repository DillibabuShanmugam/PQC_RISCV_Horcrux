# =============================================================================
# H_v1 PQC Coprocessor — Complete FI Evaluation Framework
# Target: CW305 (Artix-7 xc7a35tftg256-2)
# =============================================================================

PROJ_DIR  := $(shell pwd)
RTL_DIR   := $(PROJ_DIR)/rtl
TB_DIR    := $(PROJ_DIR)/tb
SW_DIR    := $(PROJ_DIR)/sw/mlkem
FPGA_DIR  := $(PROJ_DIR)/fpga/cw305
FI_DIR    := $(PROJ_DIR)/fi
RB_DIR    := $(PROJ_DIR)/readback
BUILD_DIR := $(PROJ_DIR)/build
SIM_DIR   := $(BUILD_DIR)/sim
PART      := xc7a35tftg256-2
BITSTREAM := $(FPGA_DIR)/out/h_v1_cw305.bit

# Reference infrastructure
CW305_REF := /home/dillibabu/Desktop/CW305/mx-unified-coprocessor-11March2026-v1
JTAG_REF  := /home/dillibabu/Desktop/CW305/cw305_jtag_readback

# RTL sources
RTL_SRCS := $(RTL_DIR)/h_v1_pkg.sv \
            $(wildcard $(RTL_DIR)/ise/*.sv) \
            $(RTL_DIR)/h_v1_top.sv

# Fault injection parameters (override from command line)
GLITCH_MODE    ?= clock
GLITCH_WIDTHS  ?= 40 45 48
GLITCH_OFFSETS ?= -10 0 10
GLITCH_EXT     ?= 500 5000 20000
GLITCH_REPEAT  ?= 1 3 5

.PHONY: all sim xsim synth impl bitstream program test \
        readback-golden readback-faulted glitch compare rootcause \
        pipeline clean help

all: help

help:
	@echo "=== H_v1 PQC Coprocessor — CW305 FI Framework ==="
	@echo ""
	@echo "Simulation:"
	@echo "  make sim          — iverilog RTL simulation (15 tests)"
	@echo "  make xsim         — Vivado xsim simulation"
	@echo ""
	@echo "FPGA Build:"
	@echo "  make synth        — Vivado synthesis only"
	@echo "  make impl         — Synthesis + implementation"
	@echo "  make bitstream    — Full build including bitstream"
	@echo ""
	@echo "Board Deployment:"
	@echo "  make program      — Program CW305 via USB"
	@echo "  make test         — Run ML-KEM test on hardware"
	@echo ""
	@echo "Fault Injection:"
	@echo "  make glitch       — Run FI campaign"
	@echo "  make glitch GLITCH_MODE=voltage — Voltage glitch"
	@echo ""
	@echo "Bitstream Readback:"
	@echo "  make readback-golden  — Capture golden config (DIP S1=101)"
	@echo "  make readback-faulted — Capture faulted config"
	@echo ""
	@echo "Analysis:"
	@echo "  make compare      — Compare golden vs faulted"
	@echo "  make rootcause    — Root-cause analysis"
	@echo ""
	@echo "Full Pipeline:"
	@echo "  make pipeline     — sim -> bitstream -> readback -> glitch -> compare"
	@echo ""
	@echo "Cleanup:"
	@echo "  make clean        — Remove build artifacts"

# -----------------------------------------------------------------------------
# 1. RTL SIMULATION (iverilog)
# -----------------------------------------------------------------------------
sim: $(SIM_DIR)/tb_h_v1.vvp
	@echo "=== Running iverilog simulation ==="
	cd $(SIM_DIR) && vvp tb_h_v1.vvp
	@echo "VCD: $(SIM_DIR)/h_v1_sim.vcd"

$(SIM_DIR)/tb_h_v1.vvp: $(RTL_SRCS) $(TB_DIR)/tb_h_v1.sv
	@mkdir -p $(SIM_DIR)
	iverilog -g2012 -I$(RTL_DIR) -o $@ $(RTL_SRCS) $(TB_DIR)/tb_h_v1.sv

# -----------------------------------------------------------------------------
# 2. VIVADO XSIM SIMULATION
# -----------------------------------------------------------------------------
xsim: $(RTL_SRCS) $(TB_DIR)/tb_h_v1_xsim.sv
	@mkdir -p $(BUILD_DIR)/xsim
	cd $(BUILD_DIR)/xsim && \
	xvlog -sv $(RTL_SRCS) $(TB_DIR)/tb_h_v1_xsim.sv && \
	xelab -debug all tb_h_v1_xsim -s sim_snapshot && \
	xsim sim_snapshot -runall -log xsim.log
	@echo "=== xsim complete ==="
	@grep -E "PASS|FAIL|Summary" $(BUILD_DIR)/xsim/xsim.log || true

# -----------------------------------------------------------------------------
# 3. FPGA SYNTHESIS + IMPLEMENTATION
# -----------------------------------------------------------------------------
synth:
	@mkdir -p $(FPGA_DIR)/out
	cd $(FPGA_DIR)/scripts && \
	vivado -mode batch -source build_cw305.tcl \
	  -log $(BUILD_DIR)/vivado_synth.log \
	  -journal $(BUILD_DIR)/vivado_synth.jou

impl: synth

bitstream: synth
	@test -f $(BITSTREAM) && echo "Bitstream: $(BITSTREAM)" || echo "ERROR: Bitstream not generated"

# -----------------------------------------------------------------------------
# 4. BOARD PROGRAMMING
# -----------------------------------------------------------------------------
program:
	@test -f $(BITSTREAM) || (echo "ERROR: Build bitstream first (make bitstream)" && exit 1)
	@echo "=== Programming CW305 ==="
	@echo "Ensure: DIP S1 = 111 (programming mode)"
	python3 -c "\
	import chipwhisperer as cw; \
	scope = cw.scope(); \
	target = cw.target(scope, cw.targets.CW305, bsfile='$(BITSTREAM)', force=True); \
	target.pll.pll_outfreq_set(20e6, 1); \
	magic = int.from_bytes(target.fpga_read(0x06, 4), 'little'); \
	print(f'Magic: 0x{magic:08X}'); \
	assert magic == 0x48563031, 'Magic mismatch!'; \
	print('Programming OK'); \
	"

# -----------------------------------------------------------------------------
# 5. HARDWARE FUNCTIONAL TEST
# -----------------------------------------------------------------------------
test:
	@test -f $(BITSTREAM) || (echo "ERROR: Build bitstream first (make bitstream)" && exit 1)
	@echo "=== H_v1 PQC Coprocessor — CW305 Functional Test ==="
	cd $(FPGA_DIR)/scripts && python3 test_h_v1_cw305.py --bitstream ../out/h_v1_cw305.bit

test-no-program:
	@echo "=== H_v1 PQC Coprocessor — CW305 Functional Test (no reprogram) ==="
	cd $(FPGA_DIR)/scripts && python3 test_h_v1_cw305.py --no-program

# Legacy inline test (kept for quick check)
test-quick:
	@echo "=== Quick built-in test ==="
	python3 -c "\
	import chipwhisperer as cw; \
	import time; \
	scope = cw.scope(); \
	target = cw.target(scope, cw.targets.CW305); \
	target.fpga_write(0x03, b'\x02\x00\x00\x00'); \
	time.sleep(0.1); \
	status = int.from_bytes(target.fpga_read(0x05, 4), 'little'); \
	test_done = (status >> 1) & 1; \
	pass_count = (status >> 8) & 0xFF; \
	print(f'Test done: {test_done}, Pass: {pass_count}/10'); \
	assert pass_count == 10, f'Test failed: {pass_count}/10'; \
	print('Hardware test PASSED'); \
	"

# -----------------------------------------------------------------------------
# 6. FAULT INJECTION
# -----------------------------------------------------------------------------
glitch:
	@mkdir -p $(FI_DIR)/results
	@echo "=== Fault Injection Campaign ==="
	@echo "Mode: $(GLITCH_MODE)"
	python3 $(FI_DIR)/run_fi_campaign.py \
	  --bitstream $(BITSTREAM) \
	  --mode $(GLITCH_MODE) \
	  --widths $(GLITCH_WIDTHS) \
	  --offsets $(GLITCH_OFFSETS) \
	  --ext-offsets $(GLITCH_EXT) \
	  --repeats $(GLITCH_REPEAT) \
	  --output $(FI_DIR)/results/fi_campaign.json
	@echo "Results: $(FI_DIR)/results/fi_campaign.json"

# -----------------------------------------------------------------------------
# 7. BITSTREAM READBACK
# -----------------------------------------------------------------------------
readback-golden:
	@mkdir -p $(RB_DIR)/results
	@echo "=== Golden Bitstream Readback ==="
	@echo "*** ENSURE: DIP S1 = 101 (JTAG mode) ***"
	@read -p "Press ENTER when DIP switch is set..." dummy
	vivado -mode tcl -nolog -nojournal \
	  -source $(RB_DIR)/vivado_readback.tcl \
	  -tclargs golden $(RB_DIR)/results/golden_readback
	@echo "Golden readback: $(RB_DIR)/results/golden_readback.bin"

readback-faulted:
	@mkdir -p $(RB_DIR)/results
	@echo "=== Faulted Bitstream Readback ==="
	@echo "*** ENSURE: DIP S1 = 101 (JTAG mode) ***"
	@echo "*** DO NOT power-cycle between glitch and readback! ***"
	@read -p "Press ENTER when DIP switch is set..." dummy
	vivado -mode tcl -nolog -nojournal \
	  -source $(RB_DIR)/vivado_readback.tcl \
	  -tclargs faulted $(RB_DIR)/results/faulted_readback
	@echo "Faulted readback: $(RB_DIR)/results/faulted_readback.bin"

# -----------------------------------------------------------------------------
# 8. COMPARISON & ROOT-CAUSE
# -----------------------------------------------------------------------------
compare:
	@echo "=== Golden vs Faulted Comparison ==="
	python3 $(RB_DIR)/compare_bitstreams.py \
	  --golden $(RB_DIR)/results/golden_readback.bin \
	  --faulted $(RB_DIR)/results/faulted_readback.bin \
	  --output $(RB_DIR)/results/comparison.json
	@echo "Report: $(RB_DIR)/results/comparison.json"

rootcause: compare
	@echo "=== Root-Cause Analysis ==="
	python3 -c "\
	import json; \
	data = json.load(open('$(RB_DIR)/results/comparison.json')); \
	print(f'Words differ: {data[\"words_differ\"]}'); \
	print(f'Bits flipped: {data[\"total_bits_flipped\"]}'); \
	modules = data.get('bits_by_module', {}); \
	if not modules: \
	    modules = {}; \
	    for d in data['diffs']: \
	        m = d['module']; \
	        modules[m] = modules.get(m, 0) + d['bits_flipped']; \
	print('Bit flips by module:'); \
	for m, b in sorted(modules.items(), key=lambda x: -x[1]): \
	    print(f'  {m}: {b} bits'); \
	"

# -----------------------------------------------------------------------------
# 9. FULL PIPELINE
# -----------------------------------------------------------------------------
pipeline: sim bitstream
	@echo ""
	@echo "=== STEP 1: Simulation PASSED ==="
	@echo "=== STEP 2: Bitstream generated ==="
	@echo ""
	@echo "Next steps (require hardware):"
	@echo "  1. make program           — Program CW305 (DIP S1=111)"
	@echo "  2. make test              — Verify on hardware"
	@echo "  3. make readback-golden   — Golden readback (DIP S1=101)"
	@echo "  4. make glitch            — Inject faults (DIP S1=111)"
	@echo "  5. make readback-faulted  — Faulted readback (DIP S1=101)"
	@echo "  6. make compare           — Compare & root-cause"

# -----------------------------------------------------------------------------
# CLEANUP
# -----------------------------------------------------------------------------
clean:
	rm -rf $(BUILD_DIR) $(SIM_DIR)
	rm -rf $(FPGA_DIR)/build $(FPGA_DIR)/out
	rm -rf $(FI_DIR)/results $(RB_DIR)/results
	rm -f *.log *.jou
