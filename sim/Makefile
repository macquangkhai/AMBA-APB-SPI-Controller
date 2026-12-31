# Vivado 2026.1 UVM 1.2 Simulation Makefile

ROOT_DIR := $(abspath ..)
RTL_DIR  := $(ROOT_DIR)/rtl
UVM_DIR  := $(ROOT_DIR)/tb/uvm
TEST     ?= spi_transfer_test
VERB     ?= UVM_LOW

RTL_FILES := \
	$(RTL_DIR)/SPI_apb_bridge.v \
	$(RTL_DIR)/SPI_Master.v \
	$(RTL_DIR)/SPI_apb_top.v

SV_INC := \
	-i $(UVM_DIR)/apb_agent \
	-i $(UVM_DIR)/spi_agent \
	-i $(UVM_DIR)/env \
	-i $(UVM_DIR)/tests

SV_FILES := \
	$(UVM_DIR)/apb_agent/apb_if.sv \
	$(UVM_DIR)/spi_agent/spi_if.sv \
	$(UVM_DIR)/env/apb_sva.sv \
	$(UVM_DIR)/apb_agent/apb_pkg.sv \
	$(UVM_DIR)/spi_agent/spi_pkg.sv \
	$(UVM_DIR)/env/spi_env_pkg.sv \
	$(UVM_DIR)/tb_top.sv

TESTS := spi_reg_test spi_transfer_test spi_corner_test spi_clk_div_bug_test spi_full_regress_test

.PHONY: all compile elab run regress cov clean

all: compile elab run

compile:
	xvlog $(RTL_FILES)
	xvlog -sv -L uvm $(SV_INC) $(SV_FILES)

elab:
	xelab -L uvm -debug typical -top tb_top -snapshot tb_snap

run:
	xsim tb_snap -R -testplusarg UVM_TESTNAME=$(TEST) -testplusarg UVM_VERBOSITY=$(VERB)

regress: compile elab
	@for t in $(TESTS); do \
		echo "========== RUNNING $$t =========="; \
		xsim tb_snap -R -testplusarg UVM_TESTNAME=$$t -testplusarg UVM_VERBOSITY=$(VERB) || exit 1; \
	done

# Note: Vivado BASIC license disables xcrg; run cumulative single-session test for merged coverage
cov: compile elab
	xsim tb_snap -R -testplusarg UVM_TESTNAME=spi_full_regress_test -testplusarg UVM_VERBOSITY=$(VERB)

clean:
	rm -rf xsim.dir .Xil $(CURDIR)/cov_work $(CURDIR)/cov_report xsim.covdb *.log *.jou *.pb *.wdb *.str webtalk*
