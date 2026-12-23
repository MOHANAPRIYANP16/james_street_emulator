# ProtocolForge Verification — Coverage Report (Server Results Pending)

Paste or attach results from `mavenserver-RH4` after running:

```bash
cd verification/sim
make regress SIM=vcs    COV=1 WAVES=0 && make cov SIM=vcs
make regress SIM=questa COV=1 WAVES=0 && make cov SIM=questa
```

## Questa Coverage Summary
- **Command:** `make regress SIM=questa COV=1 WAVES=0 && make cov SIM=questa`
- **Log / Report:** `verification/sim/logs/regress_questa.summary`, `verification/sim/logs/cov_questa.txt`
- **Functional / Assertions / Line / Branch / Cond / Toggle:** _pending server run_

## VCS Coverage Summary
- **Command:** `make regress SIM=vcs COV=1 WAVES=0 && make cov SIM=vcs`
- **Log / Report:** `verification/sim/logs/regress_vcs.summary`, `verification/sim/cov_vcs/urgReport/dashboard.txt`
- **Functional / Assertions / Line / Branch / Cond / Toggle:** _pending server run_

## Exit Targets
- All tests pass on both Questa and VCS (`>=200` trials/frames for random program & random host)
- Functional & assertion covers: 100% of non-waived items
- DUT code coverage: Line 100%, Branch 100%, Condition ≥95%, Toggle ≥90%
- Mutation checks (`verification/mutants/`): ≥8 mutants, 100% killed
