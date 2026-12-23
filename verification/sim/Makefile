# ============================================================================
# ProtocolForge UVM 1.2 Verification Makefile (Questa & VCS)
# Modeled on mavenserver-RH4 example Makefile.
# Usage:
#   make SIM=vcs|questa TEST=<name> SEED=<n> COV=1 WAVES=0
#   make regress SIM=vcs|questa
#   make nightly SIM=vcs|questa
#   make cov SIM=vcs|questa
#   make clean SIM=vcs|questa
# All compile/sim/report logs are saved under verification/sim/logs/.
# ============================================================================

SIM       ?= vcs
TEST      ?= smoke_test
SEED      ?= 1
COV       ?= 1
WAVES     ?= 0
VERB      ?= UVM_LOW
PROG_DIR  ?= ../../programs
LOG_DIR   ?= logs
WORK      ?= work
WATCHDOG_NS ?= 100000000
EXTRA_ARGS ?=

# Synopsys Verdi PLI path on mavenserver-RH4 (override if version changes)
FSDB_PATH ?= /home/cad/eda/SYNOPSYS/verdi_vX-2025.06/verdi/X-2025.06/share/PLI/VCS/LINUX64

FILELIST  := filelist.f
RUN_TAG   := $(TEST)_$(SEED)_$(SIM)

# Normalize SIM case (accept Questa/questa, VCS/vcs)
SIM_LC    := $(shell echo $(SIM) | tr '[:upper:]' '[:lower:]')

# Coverage flags
ifeq ($(COV),1)
  Q_COV_CMP := +cover=bcestf
  Q_COV_SIM := -coverage -cvgperinstance -sva
  V_COV_CMP := -cm line+cond+fsm+tgl+branch+assert -cm_dir cov_vcs/cov.vdb
  V_COV_SIM := -cm line+cond+fsm+tgl+branch+assert -cm_dir cov_vcs/cov.vdb -cm_name $(TEST)_$(SEED)
else
  Q_COV_CMP :=
  Q_COV_SIM :=
  V_COV_CMP :=
  V_COV_SIM :=
endif

# Waveform flags
ifeq ($(WAVES),1)
  Q_WAVE_DO := log -r /*;
  Q_WAVE_OPT:= -wlf $(LOG_DIR)/$(RUN_TAG).wlf
  V_WAVE_CMP:= -debug_access+all -kdb -lca -P $(FSDB_PATH)/novas.tab $(FSDB_PATH)/pli.a +define+USE_FSDB
  V_WAVE_SIM:= +FSDB +FSDBFILE=$(LOG_DIR)/$(RUN_TAG).fsdb
else
  Q_WAVE_DO :=
  Q_WAVE_OPT:=
  V_WAVE_CMP:= -debug_access+line
  V_WAVE_SIM:=
endif

.PHONY: help dirs sv_cmp run regress nightly cov covhtml covtxt cov_verdi clean \
        sv_cmp_questa run_questa cov_questa covhtml_questa clean_questa \
        sv_cmp_vcs    run_vcs    cov_vcs    covhtml_vcs    covtxt_vcs cov_verdi_vcs clean_vcs

help:
	@echo "=========================================================================="
	@echo " ProtocolForge UVM 1.2 Verification (Questa & VCS)"
	@echo "   make SIM=vcs|questa TEST=<name> SEED=<n> COV=1 WAVES=0"
	@echo "   make sv_cmp  SIM=vcs|questa   => Compile DUT + UVM TB (logs/comp_*.log)"
	@echo "   make run     SIM=vcs|questa   => Run single test (logs/<TEST>_<SEED>.log)"
	@echo "   make regress SIM=vcs|questa   => Run full regression via regress.py"
	@echo "   make nightly SIM=vcs|questa   => Run max_wait_test (waves off)"
	@echo "   make cov     SIM=vcs|questa   => Merge & report coverage (HTML + text)"
	@echo "   make covhtml SIM=vcs|questa   => Open HTML coverage report in firefox"
	@echo "   make covtxt  SIM=vcs          => Open text coverage report in vi"
	@echo "   make cov_verdi SIM=vcs        => Open coverage in Verdi"
	@echo "   make clean   SIM=vcs|questa   => Clean simulator outputs and logs"
	@echo "=========================================================================="

dirs:
	@mkdir -p $(LOG_DIR) cov_questa cov_vcs

sv_cmp: sv_cmp_$(SIM_LC)
run:    run_$(SIM_LC)
cov:    cov_$(SIM_LC)
covhtml: covhtml_$(SIM_LC)
clean:  clean_$(SIM_LC)

regress: dirs
	python3 regress.py --sim $(SIM_LC) --suite regress --cov $(COV) --waves $(WAVES) 2>&1 | tee $(LOG_DIR)/regress_$(SIM_LC).summary

nightly: dirs
	python3 regress.py --sim $(SIM_LC) --suite nightly --cov $(COV) --waves 0 2>&1 | tee $(LOG_DIR)/nightly_$(SIM_LC).summary

# ============================================================================
# Mentor / Siemens Questa
# ============================================================================
sv_cmp_questa: dirs
	vlib $(WORK)
	vmap work $(WORK)
	vlog -sv -timescale 1ns/1ps -work $(WORK) $(Q_COV_CMP) -f $(FILELIST) -l $(LOG_DIR)/comp_questa.log
	vopt +acc $(WORK).tb_top -o tb_top_opt -l $(LOG_DIR)/vopt_questa.log

run_questa: dirs
	@echo "[QUESTA] Running TEST=$(TEST) SEED=$(SEED) COV=$(COV) WAVES=$(WAVES)"
	vsim -c $(Q_COV_SIM) $(Q_WAVE_OPT) -sv_seed $(SEED) \
	  -l $(LOG_DIR)/$(RUN_TAG).log \
	  +UVM_TESTNAME=$(TEST) +UVM_VERBOSITY=$(VERB) +PROG_DIR=$(PROG_DIR) +WATCHDOG_NS=$(WATCHDOG_NS) $(EXTRA_ARGS) \
	  -do "$(Q_WAVE_DO) $(if $(filter 1,$(COV)),coverage save -onexit cov_questa/$(TEST)_$(SEED).ucdb;,) run -all; quit -f" \
	  $(WORK).tb_top_opt

cov_questa: dirs
	vcover merge cov_questa/merged.ucdb cov_questa/*.ucdb 2>&1 | tee $(LOG_DIR)/vcover_merge.log
	vcover report -cvg -details -nocompactcrossbins -codeAll -assert -directive -output $(LOG_DIR)/cov_questa.txt cov_questa/merged.ucdb
	vcover report -cvg -details -nocompactcrossbins -codeAll -assert -directive -html -htmldir cov_questa/html cov_questa/merged.ucdb

covhtml_questa:
	firefox cov_questa/html/index.html &

clean_questa:
	rm -rf $(WORK) modelsim.ini transcript* *.wlf cov_questa $(LOG_DIR) *.ucdb

# ============================================================================
# Synopsys VCS
# ============================================================================
sv_cmp_vcs: dirs
	vcs -full64 -sverilog -ntb_opts uvm-1.2 -timescale=1ns/1ps \
	  $(V_COV_CMP) $(V_WAVE_CMP) \
	  -f $(FILELIST) -top tb_top -o simv \
	  -l $(LOG_DIR)/comp_vcs.log

run_vcs: dirs
	@echo "[VCS] Running TEST=$(TEST) SEED=$(SEED) COV=$(COV) WAVES=$(WAVES)"
	./simv $(V_COV_SIM) $(V_WAVE_SIM) \
	  +ntb_random_seed=$(SEED) \
	  +UVM_TESTNAME=$(TEST) +UVM_VERBOSITY=$(VERB) +PROG_DIR=$(PROG_DIR) +WATCHDOG_NS=$(WATCHDOG_NS) $(EXTRA_ARGS) \
	  -l $(LOG_DIR)/$(RUN_TAG).log

cov_vcs: dirs
	urg -full64 -dir cov_vcs/cov.vdb -format both -report cov_vcs/urgReport 2>&1 | tee $(LOG_DIR)/urg_vcs.log

covhtml_vcs:
	firefox cov_vcs/urgReport/dashboard.html &

covtxt_vcs:
	vi cov_vcs/urgReport/dashboard.txt

cov_verdi_vcs:
	verdi -cov -covdir cov_vcs/cov.vdb &

clean_vcs:
	rm -rf simv* csrc* *.tmp *.vpd *.vdb *.key *.hdrs.h *.fsdb verdi* ucli.key cov_vcs $(LOG_DIR)
