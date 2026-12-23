// ============================================================================
// filelist.f - Compile order for Questa and VCS (run from verification/sim/)
// ============================================================================
+incdir+../../src
+incdir+../env
+incdir+../agents/host
+incdir+../agents/gpio
+incdir+../agents/rst
+incdir+../seq
+incdir+../tests
+incdir+../tb
+incdir+../sva

// DUT RTL (all 6 modules from info.yaml)
../../src/program_ram.v
../../src/register_file.v
../../src/gpio_bank.v
../../src/protocol_engine.v
../../src/host_spi.v
../../src/tt_um_mohanapriyan_protocolforge.v

// Interfaces
../tb/host_spi_if.sv
../tb/gpio_if.sv
../tb/rst_if.sv
../tb/pf_probe_if.sv

// UVM Package
../env/pf_pkg.sv

// SVA & Bind
../sva/pf_sva.sv
../sva/pf_bind.sv

// Top-level TB
../tb/tb_top.sv
