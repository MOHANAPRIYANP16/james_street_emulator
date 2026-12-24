# ProtocolForge Verification — Waivers & Exclusions

No check, coverpoint bin, assertion, or RTL code-coverage item may be waived without listing it here with a reason and receiving approval.

| ID | Tool | Scope | Item / Bin | Reason | Approved |
|---|---|---|---|---|---|
| W-LINT-01 | Verilator | `src/protocol_engine.v:29,36` | `WIDTHTRUNC` on `!ins[23:0]` | Standard Verilog logical NOT on 24-bit vector checks nonzero timeout/wait; functionally exact | Pending |
| W-LINT-02 | Verilator | `src/tt_um_mohanapriyan_protocolforge.v:10,26` | `UNUSEDSIGNAL` on `ui_in[7:3]`, `flags[7:5]` | Reserved Tiny Tapeout input pins and reserved zero status bits per `docs/spec.md` §4 & §6 | Pending |
| W-COV-01 | Questa/VCS | `cg_instr.cx_op_r` | Ops without `r[27:25]` | NOP, SET_*, WAIT, JMP, BR_PIN, WAIT_PIN, HALT, TRAP do not use `r` | Pending |
| W-COV-02 | Questa/VCS | `cg_flow.cx_br_out` | `OP_JMP x not_taken` | `JMP` is unconditional | Pending |
| W-COV-03 | Questa/VCS | `cg_state.cx_st_ev` | `START` while `RUN`/`WAIT_*` | Rejected by host SPI (`idle_commit`), tracked in `cg_host_cmd` | Pending |
| W-COV-04 | Questa/VCS | `cg_protocol` | I²C read data NACK | Controller always NACKs the single final read byte | Pending |
| W-COV-05 | Questa/VCS | `cg_host_cmd.cx_cmd_busy` | `busy_at_start=0 x busy_at_end=1` | Single host: engine cannot transition from idle to busy mid-frame (`START` commits only after `CS_N` rises) | Pending |
| W-COV-06 | VCS | `uvm_pkg` assertions | `uvm_reg_map::do_read/do_write` | Third-party UVM library internal assertions (RAL not used); DUT/TB assertions on `tb_top` are 100.00% | Pending |
| W-COV-07 | Questa/VCS | `host_spi_if`, `gpio_if` | `ui_rsv[0-4]`, `uo_out[6-7]` | Reserved Tiny Tapeout pins tied to 0 by specification | Pending |
