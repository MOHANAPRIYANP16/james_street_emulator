# ProtocolForge — SystemVerilog / UVM 1.2 Verification Plan

## 1. Scope & Execution Split (Local vs Server)

Per user direction, all verification artifacts live under `verification/`. Nothing in `src/`, `test/`, `programs/`, `tools/`, or `docs/` is modified.

| Environment | Available Tools | Role |
|---|---|---|
| **Server (`mavenserver-RH4`)** | Questa (`vlib`/`vmap`/`vlog`/`vsim`/`vcover`), Synopsys VCS (`vcs`/`simv`/`urg`), Verdi (`verdi`, `FSDB_PATH = /home/cad/eda/SYNOPSYS/verdi_vX-2025.06/verdi/X-2025.06/share/PLI/VCS/LINUX64`) | Full UVM 1.2 compilation, directed & random regressions, SVA, functional & code coverage, FSDB/WLF waveforms, mutation checks. All outputs logged under `verification/sim/logs/`. |
| **Local WSL (Ubuntu 22.04)** | `Verilator 5.051 devel (rev v5.050-87-g8113f1df7)`, `GNU Make 4.3`, `g++ 11.4.0`, `Python 3.10.12` | Fast local RTL lint and Verilator smoke testbench in `verification/verilator/` (no Questa/VCS/UVM licenses locally). |
| **Local Windows** | `Icarus Verilog 12.0`, `ModelSim ALTERA STARTER EDITION 10.5b`, `Python 3.14.3` | Existing `verify.py` (Icarus) reference only. ModelSim ASE 10.5b is **not** full Questa and lacks the licensed UVM/coverage flow required here. |

### Directory Layout (`verification/`)

```text
verification/
  tb/         tb_top.sv, host_spi_if.sv, gpio_if.sv, rst_if.sv, pf_probe_if.sv
  agents/     host/  gpio/  rst/
  env/        pf_env, pf_ref_model, pf_scoreboard, pf_coverage, pf_virtual_sequencer
  sva/        pf_sva.sv, pf_bind.sv
  seq/        host, register, ISA, random-program, fault, reset, protocol sequences
  tests/      pf_base_test and derived tests
  sim/        Makefile (Questa/VCS, modeled on server example), filelist.f,
              regress.py, testlist.yaml, logs/
  verilator/  local WSL lint + simple Verilator smoke harness
  mutants/    Phase 6 RTL copies for mutation testing (>=8 mutants)
  docs/       vplan.md, bugs.md, waivers.md, coverage_report.md
```

### Server Logging & Makefile Conventions

- Supports `make SIM=questa|vcs TEST=<name> SEED=<n> COV=1 WAVES=0`, `make regress SIM=...`, `make cov SIM=...`, plus convenience targets matching the server style (`sv_cmp`, `clean`, `covhtml`, `covtxt`, `cov_verdi`).
- `FSDB_PATH` defaults to `/home/cad/eda/SYNOPSYS/verdi_vX-2025.06/verdi/X-2025.06/share/PLI/VCS/LINUX64` (overridable on command line; PLI flags enabled only when `WAVES=1`).
- Every compile, run, merge, and report writes a dedicated log under `verification/sim/logs/` (e.g., `comp_<SIM>.log`, `<TEST>_<SEED>_<SIM>.log`, `regress_<SIM>.summary`).
- Separate coverage databases per simulator:
  - Questa: `verification/sim/cov_questa/<TEST>_<SEED>.ucdb` → merged `merged.ucdb` → `vcover report` (text & HTML).
  - VCS: `verification/sim/cov_vcs/cov.vdb` with unique `-cm_name <TEST>_<SEED>` → `urg` (text & HTML).
- Pass/fail rules: a run fails on any `UVM_ERROR`, `UVM_FATAL`, SVA failure, watchdog timeout, nonzero exit code, or missing end-of-test banner (`PF_TEST_DONE`). Seed is always printed and reproducible.

---

## 2. Requirements Traceability Matrix

Precedence: `docs/info.md` → `docs/spec.md` → task brief.

| Req ID | Requirement Summary | Directed / Random Tests | Assertions | Covergroups |
|---|---|---|---|---|
| **R-TOP-01** | Single 20 MHz clock (50 ns); `reset = !rst_n \|\| !ena`; `uo_out[7:6]==0`; `MISO=0` when `CS_N=1` | `smoke_test`, `reset_ena_storm_test`, `host_malformed_test` | A1, A11, A12 | `cg_reset`, `cg_state` |
| **R-TOP-02** | Reset or `ena=0` immediately gates `uio_oe=0` combinationally and synchronously clears registers, valid bits, status, GPIO; preserves RAM array contents | `reset_ena_storm_test`, `load_invalidate_test` | A1, A12 | `cg_reset`, `cg_state`, `cg_host_addr` |
| **R-TOP-03** | No X/Z on `uo_out` or `uio_oe` after first reset edge (even when reading unloaded `ram[pc]`) | `smoke_test`, `fault_priority_test`, `random_program_test` | A12 | `cg_fault` |
| **R-HST-01** | Host SPI mode 0, MSB-first, SCK ≤ 1 MHz, CS setup/hold/gap ≥ 200 ns; 2-FF synchronizers; frame commits on 3rd rising clk after `CS_N` rises | `smoke_test`, `host_phase_test`, `random_host_test` | A11 | `cg_phase`, `cg_host_cmd` |
| **R-HST-02** | Cmd `0x10` (48 b): write instruction & mark valid (idle only, `addr<64`) | `load_invalidate_test`, `host_malformed_test` | A5, A13 | `cg_host_cmd`, `cg_host_len`, `cg_host_addr`, `cg_reload` |
| **R-HST-03** | Cmd `0x11` (24 b) write reg, `0x12` (24 b) read reg in byte 3 (idle only, `idx<8`) | `reg_access_test`, `host_malformed_test` | A5, A13 | `cg_host_cmd`, `cg_host_len`, `cg_host_addr` |
| **R-HST-04** | Cmd `0x13` (32 b) status `{flags, code, {2'b0,pc}}` snapshot on falling SCK after bit 8; allowed while busy | `smoke_test`, `random_host_test`, `fault_priority_test` | A3, A11 | `cg_host_cmd`, `cg_host_len` |
| **R-HST-05** | Cmd `0x20` (16 b) start at valid `entry<64`; clears status, `HOST_ERR`, and GPIO latches; preserves registers and RAM | `load_invalidate_test`, `reload_protocol_test` | A5, A13 | `cg_host_cmd`, `cg_host_addr`, `cg_reload`, `cg_state` |
| **R-HST-06** | Cmd `0x21` (8 b) abort: fault `0x04`, releases OE, clears busy/done; allowed while busy and sets `0x04` even when idle | `fault_priority_test`, `random_host_test` | A2 | `cg_host_cmd`, `cg_fault`, `cg_state` |
| **R-HST-07** | Cmd `0x22` (8 b) clear status & sticky `HOST_ERR` (idle only); does not change pins or RAM | `host_malformed_test`, `reg_access_test` | A5, A13 | `cg_host_cmd`, `cg_state` |
| **R-HST-08** | Cmd `0x23` (8 b) invalidate all valid bits (idle only); RAM contents untouched | `load_invalidate_test` | A5, A13 | `cg_host_cmd`, `cg_reload` |
| **R-HST-09** | Rejected frame (unknown cmd, wrong length, out-of-range addr, invalid entry, or busy at CS fall except `0x13`/`0x21`) sets sticky `HOST_ERR` and changes nothing else | `host_malformed_test`, `random_host_test` | A5, A13 | `cg_host_cmd`, `cg_host_len`, `cg_host_addr` |
| **R-HST-10** | Status flags: bit0 BUSY, bit1 DONE, bit2 FAULT, bit3 `HOST_ERR`, bit4 READY; idle after reset = `0x10`; never BUSY & DONE together | `smoke_test`, `fault_priority_test` | A2, A3 | `cg_state` |
| **R-REG-01** | 8×8 register file: host-writable only when idle, engine-writable only when busy | `reg_access_test`, `random_program_test`, `random_host_test` | A5, A6 | `cg_instr`, `cg_data` |
| **R-ISA-00** | `0x0 NOP` (all operands 0), advances PC | `isa_nop_test`, `random_program_test` | A7 | `cg_instr`, `cg_illegal`, `cg_pc63` |
| **R-ISA-01** | `0x1 SET_OUT mask[15:8], value[7:0]` | `isa_set_out_test`, `gpio_od_test` | A4, A6, A7 | `cg_instr`, `cg_data`, `cg_gpio`, `cg_illegal` |
| **R-ISA-02** | `0x2 SET_OE mask[15:8], value[7:0]` | `isa_set_oe_test`, `gpio_od_test` | A4, A6, A7 | `cg_instr`, `cg_data`, `cg_gpio`, `cg_illegal` |
| **R-ISA-03** | `0x3 SET_OD mask[15:8], value[7:0]`; changing OD on any pin with OE=1 raises fault `0x02` without updating `od` | `isa_set_od_test`, `gpio_od_test`, `fault_priority_test` | A2, A4, A7 | `cg_instr`, `cg_data`, `cg_gpio`, `cg_fault`, `cg_illegal` |
| **R-ISA-04** | `0x4 WAIT n[23:0]` nonzero; holds PC, decrements `left`, takes exactly `n` clocks total | `isa_wait_test`, `max_wait_test` (nightly) | A8, A9 | `cg_instr`, `cg_wait`, `cg_illegal`, `cg_pc63` |
| **R-ISA-05** | `0x5 MOVI r[27:25], imm[7:0]` | `isa_movi_test`, `random_program_test` | A6, A7 | `cg_instr`, `cg_data`, `cg_illegal` |
| **R-ISA-06** | `0x6 SHOUT r, pin, dir` (dir 0=LSB right, 1=MSB left, zero fill, outgoing bit to `dout[pin]`) | `isa_shout_test`, `random_program_test` | A6, A7 | `cg_instr`, `cg_data`, `cg_illegal` |
| **R-ISA-07** | `0x7 SHIN r, pin, dir` (dir 0 inserts `pads[pin]` at MSB, 1 at LSB) | `isa_shin_test`, `random_program_test` | A6, A7 | `cg_instr`, `cg_data`, `cg_illegal` |
| **R-ISA-08** | `0x8 SAMPLE r` copies 8 synchronized `pads` bits into `rf[r]` | `isa_sample_test`, `random_program_test` | A6, A7 | `cg_instr`, `cg_data`, `cg_illegal` |
| **R-ISA-09** | `0x9 DJNZ r, addr`; `r>1` decrements and branches; `r=1` decrements to 0 and falls through; `r=0` stays 0 and falls through | `isa_djnz_test`, `pc63_test` | A6, A7 | `cg_instr`, `cg_flow`, `cg_pc63`, `cg_illegal` |
| **R-ISA-10** | `0xA JMP addr[5:0]` | `isa_jmp_test`, `pc63_test` | A7 | `cg_instr`, `cg_flow`, `cg_pc63`, `cg_illegal` |
| **R-ISA-11** | `0xB BR_PIN pin[27:25], val[24], addr[5:0]` on synchronized `pads[pin]` | `isa_br_pin_test`, `pc63_test` | A7 | `cg_instr`, `cg_flow`, `cg_pc63`, `cg_illegal` |
| **R-ISA-12** | `0xC WAIT_PIN pin[27:25], val[24], timeout[23:0]` nonzero; match wins on final sample; expiry raises fault `0x03` | `isa_wait_pin_test`, `fault_priority_test` | A2, A7, A8 | `cg_instr`, `cg_waitpin`, `cg_fault`, `cg_illegal`, `cg_pc63` |
| **R-ISA-13** | `0xD OUTREG r[27:25], mask[7:0]` masked GPIO write from `rf[r]` | `isa_outreg_test`, `gpio_od_test` | A4, A6, A7 | `cg_instr`, `cg_data`, `cg_gpio`, `cg_illegal` |
| **R-ISA-14** | `0xE HALT` sets DONE, clears BUSY, preserves `uio_out` and `uio_oe` until next start/abort/reset | `isa_halt_test`, `pc63_test` | A3, A10 | `cg_instr`, `cg_state`, `cg_pc63`, `cg_illegal` |
| **R-ISA-15** | `0xF TRAP code[6:0]` sets fault `0x80 \| code`, clears OE/BUSY/DONE | `isa_trap_test`, `fault_priority_test`, `pc63_test` | A2, A7 | `cg_instr`, `cg_fault`, `cg_pc63`, `cg_illegal` |
| **R-FLT-01** | Fault codes `0x01` unloaded, `0x02` reserved/unsafe `SET_OD`, `0x03` timeout, `0x04` abort, `0x05` PC63 fall-through, `0x80..0xFF` TRAP | `illegal_encoding_test`, `fault_priority_test`, `pc63_test` | A2, A7 | `cg_fault`, `cg_illegal`, `cg_pc63` |
| **R-FLT-02** | Fault priority: abort > unloaded > illegal/unsafe > TRAP > timeout > overflow | `fault_priority_test` | A2 | `cg_fault` |
| **R-FLT-03** | On fault: PC stays on faulting instruction, `DONE=0`, `BUSY=0`, `OE=0`, `dout`/`od` preserved; only overflow performs retiring instruction's side effects first (OE still cleared) | `fault_priority_test`, `pc63_test` | A2 | `cg_fault`, `cg_pc63` |
| **R-GPIO-01** | Open-drain: `uio_out = dout & ~od`; `uio_oe = oe & ~(od & dout)`; 2-FF pad sync usable on 3rd rising clk | `gpio_od_test`, `proto_i2c_test` | A4 | `cg_gpio` |
| **R-PRO-01** | UART TX/RX (9600 & 115200 baud, `programs/tx*.hex`, `rx*.hex`, framing error `0x81`) | `proto_uart_test`, `reload_protocol_test` | A1..A13 | `cg_protocol`, `cg_reload` |
| **R-PRO-02** | SPI mode 0 controller (100 kHz & 1 MHz, `programs/spi*.hex`, full-duplex, timing checks) | `proto_spi_test`, `reload_protocol_test` | A1..A13 | `cg_protocol`, `cg_reload` |
| **R-PRO-03** | I²C controller (`programs/i2c*.hex`, addr `0x50`, R/W, ACK, addr NACK, data NACK, stretch, stuck SCL, wired-AND) | `proto_i2c_test`, `reload_protocol_test` | A1..A13 | `cg_protocol`, `cg_reload` |
| **R-PRO-04** | Reload sequence on unchanged silicon: invalidate → load → run protocol A → reload → protocol B | `reload_protocol_test` | A5, A13 | `cg_reload`, `cg_protocol` |

---

## 3. Assertions List (A1–A13)

Every assertion includes a paired `cover property` to prove non-vacuity. All disabled on `reset` except A1 (which checks reset directly).

1. **A1**: `(!rst_n \|\| !ena)` immediately forces `uio_oe == 8'h00`; after the next rising `clk`, `busy==0`, `done==0`, `code==0`, `pc==0`, `flags==8'h10`, `rf[0:7]==0`, `memory.valid==0`, `dout==0`, `oe==0`, `od==0`.
2. **A2**: `code != 8'h00` implies `uio_oe == 8'h00 && busy == 1'b0 && done == 1'b0`.
3. **A3**: `!(busy && done)` and `uo_out[1] == !busy`.
4. **A4**: `((gpio.od & uio_oe) & uio_out) == 8'h00` (no open-drain pin with OE set is driven high).
5. **A5**: While `busy == 1'b1`: `!ram_we && !host_we && !invalidate && !clear`.
6. **A6**: While `busy == 1'b0`: `!core_we && !issue`.
7. **A7**: While `busy == 1'b1 && !memory.loaded`: `!issue && !core_we`.
8. **A8**: During `WAIT`/`WAIT_PIN` wait cycles (`waiting && !release_pins`): `pc` is stable and `left` decrements by 1.
9. **A9**: `WAIT n` retires after exactly `n` clocks (tracked with a local variable; no 24-bit unroll; aborted/reset runs exit cleanly).
10. **A10**: After `HALT` (`done == 1`), `uio_out` and `uio_oe` remain constant until next `start`, `aborting`, or `reset`.
11. **A11**: `ui_in[2] == 1'b1` implies `uo_out[0] == 1'b0`; `uo_out[7:6] == 2'b00` always.
12. **A12**: After the first reset edge (`rst_seen`), `!$isunknown(uo_out) && !$isunknown(uio_oe)`.
13. **A13**: A rejected host frame (`finish && !valid_cmd`) sets `host.err` to 1 and leaves `memory.valid`, `registers.rf`, `engine.pc/busy/done/code/left`, and `gpio.dout/oe/od` unchanged.

---

## 4. Functional Coverage Plan

All covergroups sample from **monitored** state/transactions (never stimulus intent).

| Covergroup | Bins | Crosses / Planned `ignore_bins` | Target Test(s) |
|---|---|---|---|
| `cg_instr` | 16 opcodes retired; `r` 0..7; `pin` 0..7; `dir` 0/1 | `op x r` (ignore ops without `r`: NOP, SET_*, WAIT, JMP, HALT, TRAP); `pin x dir` for SHOUT & SHIN | `isa_*_test`, `random_program_test` |
| `cg_data` | `imm`, `mask`, reg val: `00`, `FF`, `55`, `AA`, one-hot, other | Per opcode with `imm`/`mask`/reg | `isa_*_test`, `random_program_test` |
| `cg_wait` | `WAIT n`: `1`, `2`, `3..15`, `16..255`, `256..65535`, `65536..FFFFFE`, `FFFFFF` | — | `isa_wait_test`, `max_wait_test` (nightly) |
| `cg_waitpin` | match first / middle / final sample; timeout; `timeout=1`; expected val 0/1 | `pin x val x outcome` | `isa_wait_pin_test`, `fault_priority_test` |
| `cg_flow` | `DJNZ` `r=0`, `1`, `>1`; `BR_PIN` taken/not; `JMP` fwd/bwd/self; entry/target `0`, `1..62`, `63` | `branch_op x outcome` | `isa_djnz_test`, `isa_br_pin_test`, `isa_jmp_test`, `pc63_test` |
| `cg_illegal` | Walking-1 over every reserved bit of every opcode; `WAIT 0`; `WAIT_PIN timeout=0` | `op x bit` (ignore operand bits; all 16 opcodes defined so no unused-opcode bin) | `illegal_encoding_test` |
| `cg_fault` | Codes `01`, `02`, `03`, `04`, `05`, `TRAP` (`0`, `1`, `127`, other); abort colliding with `HALT`, `TRAP`, timeout, overflow | `fault x op` (ignore impossible pairs, e.g., `03` on non-`WAIT_PIN`, `80..FF` on non-`TRAP`, `05` on `HALT`/`JMP`/`TRAP`) | `fault_priority_test`, `pc63_test`, `illegal_encoding_test` |
| `cg_pc63` | At PC 63: `HALT`, `TRAP`, taken branch, fall-through for each non-branch op, `DJNZ`/`BR_PIN` not taken | — | `pc63_test` |
| `cg_gpio` | Per pin: input, push-pull 0/1, OD low/released; OE & OD transitions; safe & unsafe `SET_OD`; mask `00` and `FF` | `pin x mode` | `gpio_od_test`, `isa_set_od_test` |
| `cg_state` | `IDLE`, `RUN`, `WAIT_CYC`, `WAIT_PIN`, `DONE`, `FAULT` and transitions | `state x {abort, reset, ena_low, start}` (ignore `start` while `RUN`/`WAIT_*` as host rejects it — tracked in `cg_host_cmd`) | `reset_ena_storm_test`, `fault_priority_test`, `random_host_test` |
| `cg_host_cmd` | `10,11,12,13,20,21,22,23`, unknown; accepted/rejected | `cmd x busy_at_start x busy_at_end` (ignore `start` 0→1 during non-start frame; single host) | `host_malformed_test`, `random_host_test` |
| `cg_host_len` | `0`, `1..7`, `8`, `16`, `24`, `32`, `47`, `48`, `49`, `>=50`, other | `cmd x {short, exact, long}` | `host_malformed_test`, `random_host_test` |
| `cg_host_addr` | instr `0`, `1..62`, `63`, `>=64`; reg `0..7`, `>=8`; start valid/invalid | — | `load_invalidate_test`, `host_malformed_test` |
| `cg_phase` | CS and SCK edge offset within 50 ns `clk` period (≥8 buckets, excluding coincident edges) | — | `host_phase_test`, `random_host_test` |
| `cg_reset` | `{rst_n, ena}` during idle, frame, run, wait, MISO reply, UART, SPI, I²C | `source x activity` | `reset_ena_storm_test` |
| `cg_reload` | invalidate+load, partial overwrite, restart w/o reload, protocol A → B ordered pairs | ordered protocol pairs | `load_invalidate_test`, `reload_protocol_test` |
| `cg_protocol` | UART TX/RX × `{9600,115200}` × data class × framing err; SPI × `{100k,1M}` × data class; I²C R/W × `{ACK, addr NACK, data NACK, stretch, stuck SCL}` | as listed (ignore I²C read data NACK since controller always NACKs final read byte) | `proto_uart_test`, `proto_spi_test`, `proto_i2c_test` |

---

## 5. Mutation Testing Plan (Phase 6)

Copies of `src/*.v` go into `verification/mutants/`. Minimum 8 mutants, all must be killed by the regression:

1. `M1_timeout_off_by_one`: `WAIT_PIN` expiry at `ticks==2` or `ticks==0` instead of `ticks==1`.
2. `M2_pc63_wrap`: remove `pc==63` overflow check in `protocol_engine.v`.
3. `M3_missing_oe_release`: drop `if (release_pins) oe <= 0;` in `gpio_bank.v`.
4. `M4_wrong_fault_priority`: swap `illegal` and `loaded` priority (or `aborting` and `TRAP`).
5. `M5_busy_host_write`: drop `!occupied` check in `host_spi.v` `idle_commit`.
6. `M6_od_drive_high`: change `uio_out = dout & ~od;` to `uio_out = dout;`.
7. `M7_djnz_zero_wrap`: change `x > 1` / `x != 0` so `DJNZ` with `r=0` wraps to `0xFF` and branches.
8. `M8_overflow_no_side_effect`: remove `|| reason==PF_OVERFLOW` from `issue` in `protocol_engine.v`.
9. `M9_unsafe_od_allowed`: force `unsafe_mode = 0` in `gpio_bank.v`.
10. `M10_wait_len_off_by_one`: change `ticks > 1` to `ticks > 0` in `protocol_engine.v`.

---

## 6. Spec / Documentation / RTL Observations & Conflicts (Phase 0)

**Resolution after Phase 0.** The table below records the initial review. Items 1-3 are reconciled in the front end. Abort always sets 04, ena low gates OE and resets state, and read preload and commit share idle_frame. Items 4-5 retain validity-only reset and count saturation. Icarus checks unknown RAM isolation and 49, 50, 64, 112 and 256-bit rejection. Item 6 now has directed Python checks for faults, dynamic two-stage sampling, reset and abort. Independent UVM and commercial simulator checks remain separate.

| # | Location | Observation |
|---|---|---|
| 1 | `docs/spec.md` §6 (cmd `0x21`) vs `docs/info.md` / `src/protocol_engine.v:47` | `spec.md` says abort is "available while busy" (does not state idle behavior). `info.md` explicitly states "Abort reports fault 04 even when idle", and RTL implements `info.md`. By precedence, `info.md` governs. |
| 2 | `src/tt_um_mohanapriyan_protocolforge.v:15` vs `:20` | **RESOLVED in RTL:** User updated comment on line 15 to document immediate OE masking and synchronous reset. Verification actively drives and checks `ena=0`. |
| 3 | `src/host_spi.v:28,73` | **RESOLVED in RTL:** User introduced `wire idle_frame = !occupied && !busy;` and gated `0x12` MISO preload with `idle_frame` to match `read_ok`. |
| 4 | `src/program_ram.v:16` & `src/protocol_engine.v:49` | `reset`/`invalidate` clears `valid` but intentionally leaves `ram[]` uninitialized/stale. When `loaded==0`, `protocol_engine.v:49` checks `!loaded` before `illegal \|\| unsafe_mode`, preventing X-leakage from uninitialized `ram[]` in 4-state simulation. Needs explicit check on Questa/VCS. |
| 5 | `src/host_spi.v:65-66` | **RESOLVED (commented) in RTL:** `count` is 6 bits and saturates at `49` ("one bit beyond the maximum legal frame to prevent wrap"). Frame lengths `49` and `>=50` are rejected identically. |
| 6 | `test/model.py` vs `src/protocol_engine.v` | `test/model.py` is intentionally incomplete (omits `unsafe_mode`, unloaded fetch, PC63 overflow, reserved bits, `WAIT 0`/`WAIT_PIN timeout=0`, abort, reset, and dynamic pad updates). `pf_ref_model` will be written independently from the spec, using `test/model.py` only as a cross-check. |
| 7 | `verify.py` vs Hard Rule 1 | `verify.py:26-27` calls `tools/assembler.py:build()`, which rewrites `programs/*.hex` and `programs/*.bin` in place. Therefore `verify.py` was **not** run in Phase 0 to keep `programs/` untouched. Existing baseline log is recorded in `docs/verification.txt` (18,911,464 cycles PASS, Icarus 12). |
| 8 | WSL `verilator --lint-only -Wall` | Clean functional elaboration; 4 benign lint warnings: `WIDTHTRUNC` on `!ins[23:0]` (`protocol_engine.v:29,36`), `UNUSEDSIGNAL` on `ui_in[7:3]` (`tt_um_mohanapriyan_protocolforge.v:10`), and `UNUSEDSIGNAL` on `flags[7:5]` (`tt_um_mohanapriyan_protocolforge.v:26`). No RTL edit needed; waived in Verilator lint command line. |

---

## 7. Open Questions Before Phase 1

1. **Nightly `max_wait_test`**: Should the full `16,777,215`-cycle `WAIT` test run only in a separate `make nightly SIM=...` target (waves off) so `make regress` stays fast?
2. **Server simulator defaults & Verdi**: On `mavenserver-RH4`, do you want `SIM=VCS` (as in your example Makefile) as the default, and should `WAVES=1` enable FSDB via `FSDB_PATH` by default on VCS?
3. **Host phase sweep**: Should `cg_phase` exclude the exact clock-edge coincidence window (and how wide — e.g. ±1 ns)?
4. **Local WSL Verilator**: In Phase 1, do you want a lightweight standalone C++/SV Verilator smoke test in `verification/verilator/` alongside the full server UVM 1.2 environment?
5. **Existing `verify.py` baseline**: Since `verify.py` rewrites `programs/*.hex` and `.bin`, is `docs/verification.txt` sufficient for Phase 0, or do you want `verify.py` re-run?
