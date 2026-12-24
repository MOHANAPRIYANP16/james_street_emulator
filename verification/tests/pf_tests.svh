// ============================================================================
// pf_tests.svh - pf_base_test and all derived UVM test classes
// ============================================================================
`ifndef PF_TESTS_SVH
`define PF_TESTS_SVH

class pf_base_test extends uvm_test;
  `uvm_component_utils(pf_base_test)
  pf_env env;

  function new(string name = "pf_base_test", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    env = pf_env::type_id::create("env", this);
  endfunction

  virtual function void report_phase(uvm_phase phase);
    uvm_report_server svr = uvm_report_server::get_server();
    super.report_phase(phase);
    if (svr.get_severity_count(UVM_ERROR) == 0 && svr.get_severity_count(UVM_FATAL) == 0) begin
      `uvm_info("PF_TEST_DONE", $sformatf("PASS %s", get_type_name()), UVM_NONE)
    end else begin
      `uvm_info("PF_TEST_FAIL", $sformatf("FAIL %s (errors=%0d fatals=%0d)",
                get_type_name(), svr.get_severity_count(UVM_ERROR),
                svr.get_severity_count(UVM_FATAL)), UVM_NONE)
    end
  endfunction
endclass

`define PF_DEFINE_TEST(TNAME, VSEQ) \
  class TNAME extends pf_base_test; \
    `uvm_component_utils(TNAME) \
    function new(string name = `"TNAME`", uvm_component parent = null); \
      super.new(name, parent); \
    endfunction \
    virtual task run_phase(uvm_phase phase); \
      VSEQ seq = VSEQ::type_id::create("seq"); \
      phase.raise_objection(this); \
      seq.start(env.vseqr); \
      phase.drop_objection(this); \
    endtask \
  endclass

`PF_DEFINE_TEST(smoke_test,            pf_smoke_vseq)
`PF_DEFINE_TEST(reg_access_test,       pf_reg_access_vseq)
`PF_DEFINE_TEST(host_malformed_test,   pf_host_malformed_vseq)
`PF_DEFINE_TEST(host_phase_test,       pf_host_phase_vseq)
`PF_DEFINE_TEST(load_invalidate_test,  pf_load_invalidate_vseq)
`PF_DEFINE_TEST(isa_directed_test,     pf_isa_directed_vseq)
`PF_DEFINE_TEST(illegal_encoding_test, pf_illegal_encoding_vseq)
`PF_DEFINE_TEST(pc63_test,             pf_pc63_vseq)
`PF_DEFINE_TEST(fault_priority_test,   pf_fault_priority_vseq)
`PF_DEFINE_TEST(gpio_od_test,          pf_gpio_od_vseq)
`PF_DEFINE_TEST(reset_ena_storm_test,  pf_reset_ena_storm_vseq)
`PF_DEFINE_TEST(random_program_test,   pf_random_program_vseq)
`PF_DEFINE_TEST(random_host_test,      pf_random_host_vseq)
`PF_DEFINE_TEST(proto_uart_test,       pf_proto_uart_vseq)
`PF_DEFINE_TEST(proto_spi_test,        pf_proto_spi_vseq)
`PF_DEFINE_TEST(proto_i2c_test,        pf_proto_i2c_vseq)
`PF_DEFINE_TEST(reload_protocol_test,  pf_reload_protocol_vseq)
`PF_DEFINE_TEST(max_wait_test,         pf_max_wait_vseq)
`PF_DEFINE_TEST(coverage_closure_test, pf_coverage_closure_vseq)

`endif
