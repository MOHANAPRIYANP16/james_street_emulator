PYTHON ?= python3
PROJECT_SOURCES = program_ram.v register_file.v gpio_bank.v protocol_engine.v host_spi.v tt_um_mohanapriyan_protocolforge.v
.PHONY: test
test: ../src/isa_defs.vh $(addprefix ../src/,$(PROJECT_SOURCES))
	cd .. && $(PYTHON) -B verify.py
