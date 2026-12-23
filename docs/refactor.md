# Modular front-end verification

The Windows entry point `python -B verify.py` passed 18,911,464 simulated clocks using Icarus 12. See [Windows log](verification.txt) and [module hierarchy](hierarchy.md). All eight images use the unchanged 16-opcode ISA. The extended run finishes at the same tick as the original. The testbench checks the actual RAM, GPIO, host, engine and register-file instance interfaces.

| Check | Result |
|---|---|
| Directed host, busy, malformed frames, abort, reset, timeout, invalid operands, PC boundaries | Pass |
| Python ISA model, seed 20261223 | 16 streams, 978 edge comparisons, plus 16 malformed words |
| UART | 9600 and 115200, five TX and five RX bytes and one framing failure per rate |
| Full-duplex SPI mode 0 | Eight transfers at each of 100 kHz and 1 MHz |
| I²C | Seven transfers covering read, write, ACK/NACK and stretch, plus stuck SCL |
| WAIT | Full 16,777,215-cycle expiry passed |
| Windows Icarus elaboration | -Wall -g2012 -I src -tnull with all six units, no diagnostics |

## Comparison to the original

The original Windows James_street.zip is the private checkpoint. The new James_street_modular.zip excludes both archives. Use `python -B test/lockstep.py path/to/James_street.zip` with the original ZIP to repeat the comparison. The normal verify.py command has no archive dependency.

On Linux the first comparison attempt stopped before simulation because a Python standard-library package shadowed test.model. Adding test/__init__.py resolved the import. The Linux Icarus run then passed the full regression with both designs receiving identical inputs. Every falling edge after rising-edge execution compared UO, UIO data and enable, PC, fault code, delay counter, validity map and all eight registers. See [comparison output](lockstep.txt). This demonstrates agreement for the exercised traces. It is not a formal proof over every possible input sequence.

## Generic synthesis

Command from the project root with YoWASP Yosys 0.72 on Linux:

```sh
yowasp-yosys -p 'read_verilog -Isrc src/*.v; hierarchy -check -top tt_um_mohanapriyan_protocolforge; stat; synth -top tt_um_mohanapriyan_protocolforge; check -assert'
```

The hierarchy included all five children. Final check reported zero problems. ABC emitted 91 identical messages about combinational networks in its mapping passes. The 7,459 generic cell count includes children. It does not establish IHP area, timing, tile fit or physical feasibility. No physical flow was run.

Selected synthesis output and SHA-256 of the input files (LF text):

```
=== design hierarchy ===

        +----------Count including submodules.
        | 
     7459 tt_um_mohanapriyan_protocolforge
      191 gpio_bank
      341 host_spi
     6090 program_ram
      615 protocol_engine
      220 register_file

10. Executing CHECK pass (checking for obvious problems).
Checking module tt_um_mohanapriyan_protocolforge...
Checking module register_file...
Checking module protocol_engine...
Checking module program_ram...
Checking module host_spi...
Checking module gpio_bank...
Found and reported 0 problems.

End of script. Logfile hash: 4b518afb65, time: 6.75s, user: 6.75s, system: 0.00s
Yosys 0.72 (git sha1 fef57373c, Release, Clang /workspace/YoWASP/yosys/wasi-sdk-33.0-x86_64-linux/share/cmake/../..//bin/clang++ 22.1.0)
Time spent: 82% 1x abc (5 sec), 4% 42x opt_expr (0 sec), ...
e925ae1d136db6e1c52c93ea62dd589a4b7fce481fd07fa57cf2153d81fba701  src/config.json
3303ea08771a74213adc1bfd3e1570d0be6aafcea0053be36dd8258277b4a096  src/gpio_bank.v
80ad772cf487f6ac63222ed0f216b0358ccbf71118f3256cfe97c7428aee23bb  src/host_spi.v
1e3d73c2d37d3f626fb22e643d71eef8ae5bbf8f12b65031fc4b7f2d71ce8b28  src/isa_defs.vh
59efedc3667cbd95bc13f9e87ec689229dbf8b664ebf812fd21cc7d5cada2d02  src/program_ram.v
7c6e1e59b514a1376a90be392f55daf655f4214af083639cc643a6d4eb915ab8  src/protocol_engine.v
70d9dc8c7a870a7711c77ff6e190ea0fdfdf6c4ff506eebb632f36a4270ce506  src/register_file.v
d538a996dc510e64fea287df706e2c45455c4c109062a69519f8bfa0dab56baf  src/tt_um_mohanapriyan_protocolforge.v
```
