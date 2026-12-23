# ProtocolForge • James_street

A programmable eight-pin waveform engine for the [Jane Street challenge](https://blog.janestreet.com/protocol-emulator-asic-competition/). Front end only. The proposed 8×4 CMOS5L footprint and 20 MHz operating point are unverified physical targets.

## Reproduce

From this directory, with Python 3.10+ and Icarus Verilog 12 (iverilog and vvp on PATH), run these commands. No pip packages are required.

```powershell
python -B verify.py
# On the development PC if the store python alias is unavailable
& "$HOME\.cache\codex-runtimes\codex-primary-runtime\dependencies\python\python.exe" -B verify.py
```

```sh
python3 -B verify.py
# Optional generic synthesis only, using native Yosys
yosys -p 'read_verilog -Isrc src/*.v; synth -top tt_um_mohanapriyan_protocolforge; check -assert'
```

The runner rebuilds all .hex and big-endian .bin files, generates test vectors in a temporary directory, compiles the top and runs a self-checking simulation. Allow a few minutes for the full-length WAIT. An assertion, timeout or nonzero subprocess exit fails the run. [Latest regression](verification/docs/conflict-check.txt). [Previous modular baseline](docs/verification.txt). See [refactor checks](docs/refactor.md).

## Build a waveform

Write one mnemonic and unsigned decimal or 0x-prefixed operands per line. Commas are optional. Use numeric register and pin indices, labels ending in a colon, and # comments. See [the preserved design and architecture diagram](docs/spec.md) sections 3–6 for the wiring, ISA and host frames. See [implementation notes](docs/info.md) for the final behavior.

```sh
python tools/assembler.py programs/tx115200.asm
```

Supply an asynchronous full-duplex exchange callback for your transport. Each call transfers exactly one CS frame. In an async function, for example, to transmit 0x55 then inspect completion:

```python
from pathlib import Path
from tools.loader import Loader
host = Loader(exchange)
await host.load(Path("programs/tx115200.bin").read_bytes(), {0: 0x55})
flags, code, pc = await host.status()
while flags & 1:
    flags, code, pc = await host.status()
if flags != 18:
    raise RuntimeError((flags, code, pc))
```

No physical adapter is included. Use a single host. Loading checks idle, aborts to release pins, clears status, invalidates RAM, writes the image, verifies requested registers, checks status and starts. The ISA has no instruction RAM readback command. The testbench uses recorded loader traffic and checks real RTL responses.

## Design and verification log

1. Based the interface and project metadata on [Tiny Tapeout IHP main at 3b87b05](https://github.com/TinyTapeout/ttihp-verilog-template/tree/3b87b05b738e62103995470f655c4d218d6407fb). Original config in docs/template.json. Changed CLOCK_PERIOD from 20 to 50 ns to match 20 MHz. CI and physical workflows intentionally excluded.
2. Implemented the separate host and generic sequencer. The [module hierarchy](docs/hierarchy.md) separates RAM, register arbitration, GPIO, engine and host control. Shared definitions in src/isa_defs.vh follow spec §5. The 24-bit remaining count and stable PC implement both waits.
3. Built eight images, then tested single-design reloads and pin behavior with Icarus and generated SystemVerilog checks. This suite replaces the suggested cocotb dependency. The initial short run passed 2,108,384 clocks. The extended suite adds phase cases and maximum WAIT expiry.
4. AI disclosure — OpenAI Codex generated RTL, tooling, programs, documentation and tests from the supplied specification and executed the verification. Template license included. Confirm project licensing and authorship before any publication.

No gate-level, pad, FPGA, board, formal proof, layout, timing closure, area, DRC, LVS or submission work. The original proposal includes future phases outside this delivery.
