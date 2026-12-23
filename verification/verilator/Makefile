# Local WSL Verilator smoke build & run (does not modify src/)
SRC_DIR  := ../../src
SRCS     := $(SRC_DIR)/program_ram.v \
            $(SRC_DIR)/register_file.v \
            $(SRC_DIR)/gpio_bank.v \
            $(SRC_DIR)/protocol_engine.v \
            $(SRC_DIR)/host_spi.v \
            $(SRC_DIR)/tt_um_mohanapriyan_protocolforge.v
TOP      := tt_um_mohanapriyan_protocolforge
LOG_DIR  := ../sim/logs

.PHONY: all lint run clean

all: run

lint:
	@mkdir -p $(LOG_DIR)
	verilator --lint-only -Wall -Wno-DECLFILENAME -Wno-WIDTHTRUNC -Wno-UNUSEDSIGNAL \
	  -I$(SRC_DIR) --top-module $(TOP) $(SRCS) 2>&1 | tee $(LOG_DIR)/verilator_lint.log

run: lint
	@mkdir -p $(LOG_DIR)
	verilator --cc --exe --build -j 0 \
	  -Wno-DECLFILENAME -Wno-WIDTHTRUNC -Wno-UNUSEDSIGNAL \
	  -I$(SRC_DIR) --top-module $(TOP) $(SRCS) sim_main.cpp \
	  --Mdir obj_dir -o pf_smoke 2>&1 | tee $(LOG_DIR)/verilator_build.log
	./obj_dir/pf_smoke 2>&1 | tee $(LOG_DIR)/verilator_smoke.log

clean:
	rm -rf obj_dir
