# ProtocolForge Verification — Coverage Report

## Latest Verified Server Results (Commit `01d1a59`, 25/25 PASS on Both Simulators)

- **VCS `X-2025.06`:** **`25 PASS, 0 FAIL`** (`verification/sim/logs/regress_vcs.summary`)
- **Questa `2024.1_2`:** **`25 PASS, 0 FAIL`** (`verification/sim/logs/regress_questa.summary`)
- **Assertions & Cover Properties (`tb_top`):** **100.00%** on both simulators (17/17 covers hit, 0 failures across ~7.82M cycles).

### DUT Code Coverage (`tb_top.dut` from `cov_vcs/urgReport/hierarchy.txt`)

| Instance | Line | Cond | Toggle | Branch | Score |
|---|---|---|---|---|---|
| **`dut` (total)** | **100.00%** | **94.39%** | **94.17%** | **98.96%** | **97.51%** |
| `engine` | 100.00% | 98.45% | 94.51% | 100.00% | 98.24% |
| `gpio` | 100.00% | 100.00% | 100.00% | 100.00% | 100.00% |
| `registers` | 100.00% | — | 100.00% | 100.00% | 100.00% |
| `memory` | 100.00% | 100.00% | 98.63% | 100.00% | 99.66% |
| `host` | 100.00% | 90.48% | 95.56% | 94.44% | 95.12% |

### Functional Coverage (`cov_vcs/urgReport/groups.txt`)
- Overall before closure test: **84.54%** (5/17 covergroups at 100.00%: `cg_gpio`, `cg_host_addr`, `cg_protocol`, `cg_reload`, `cg_phase`).
- `coverage_closure_test` + `ignore_bins` added to close remaining reachable bins (`cg_waitpin`, `cg_reset`, `cg_fault.cp_coll`, `cg_illegal`, `cg_pc63`, `cg_wait`, `cg_host_len`, `cg_flow`, `cg_data`, `cg_instr`, plus `host_spi` / `protocol_engine` / top cond+branch).

### Next Server Re-Run (Closure + Nightly + Mutation Check)
```bash
cd ~/mohan_projects/james_street_emulator
git pull origin main
cd verification/sim
rm -rf cov_vcs cov_questa
make regress SIM=vcs    COV=1 WAVES=0 && make cov SIM=vcs
make regress SIM=questa COV=1 WAVES=0 && make cov SIM=questa
make nightly SIM=vcs    COV=1 WAVES=0
python3 ../mutants/run_mutants.py --sim vcs
```
