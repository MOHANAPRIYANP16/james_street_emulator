# ProtocolForge — `verification/`

Complete UVM 1.2 verification environment for **Questa** and **Synopsys VCS** (run on `mavenserver-RH4`), plus a local **WSL Verilator** smoke harness.

## 1. Run on Server (`mavenserver-RH4`)

Copy the project folder (`src/`, `programs/`, `verification/`) to the server, then run:

```bash
cd verification/sim

# Synopsys VCS (default)
make regress SIM=vcs COV=1 WAVES=0
make cov SIM=vcs

# Siemens / Mentor Questa
make regress SIM=questa COV=1 WAVES=0
make cov SIM=questa

# Single test with waveforms (FSDB on VCS via FSDB_PATH, WLF on Questa)
make sv_cmp SIM=vcs WAVES=1
make run    SIM=vcs TEST=proto_i2c_test SEED=1 WAVES=1

# Nightly max 24-bit WAIT (16,777,215 cycles, waves off)
make nightly SIM=vcs COV=1 WAVES=0
```

All outputs are saved under `verification/sim/logs/`:
- `comp_<sim>.log` — compile log
- `<TEST>_<SEED>_<sim>.log` — simulation log (must contain `PF_TEST_DONE` and 0 `UVM_ERROR`/`UVM_FATAL`/SVA errors)
- `regress_<sim>.summary` / `nightly_<sim>.summary` — regression pass/fail summary
- `cov_questa.txt` / `cov_vcs/urgReport/dashboard.txt` — coverage reports

Override `FSDB_PATH` on the command line if Verdi moves:
```bash
make sv_cmp SIM=vcs WAVES=1 FSDB_PATH=/path/to/verdi/share/PLI/VCS/LINUX64
```

## 2. Run Local Verilator Smoke Test (WSL)

```bash
cd verification/verilator
make run
```

Logs go to `verification/sim/logs/verilator_lint.log`, `verilator_build.log`, and `verilator_smoke.log`.

## 3. Docs
- [vplan.md](docs/vplan.md) — requirements, assertions A1–A13, 17 covergroups, mutation plan
- [bugs.md](docs/bugs.md) — spec vs RTL bug log
- [waivers.md](docs/waivers.md) — lint and coverage waivers awaiting approval
- [coverage_report.md](docs/coverage_report.md) — template for server coverage results
