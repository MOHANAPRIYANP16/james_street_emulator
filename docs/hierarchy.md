# ProtocolForge RTL hierarchy

The top-level tt_um_mohanapriyan_protocolforge maps the external pins and wires five child instances. Each module is in its own identically named .v file. The shared isa_defs.vh header defines all opcodes, status bit positions and fault codes. Compile the six units listed in info.yaml with src on the include path. No extra clock or pipeline stage was added.

```mermaid
flowchart LR
  subgraph tt_um_mohanapriyan_protocolforge
    host[host_spi / host]
    memory[program_ram / memory]
    registers[register_file / registers]
    engine[protocol_engine / engine]
    gpio[gpio_bank / gpio]
    host -->|write or invalidate| memory
    memory -->|entry valid| host
    host <-->|idle access| registers
    engine <-->|read and write| registers
    host <-->|start, abort, clear, status| engine
    memory <-->|PC, instruction and validity| engine
    engine <-->|masked writes, release and synchronized samples| gpio
  end
  SPI[Host UI and UO] <--> host
  gpio <--> UIO[Target pads]
```

## Edge behavior

* All five instances share clk and reset. SPI synchronizers generate edge indications. Host writes commit from the staged command on the synchronized CS rising edge. Reading status snapshots flags, fault and PC.
* Program RAM has asynchronous instruction and validity reads. Register reads are combinational. Busy selects engine write ownership. A host frame that began busy cannot acquire write ownership mid-frame.
* Engine issue drives register and GPIO controls before the retiring clock edge. Both waits hold PC and use a 24-bit remaining count. A successful final pin sample takes priority over expiry.
* GPIO owns pad sampling, data, direction and open-drain state. Changing enabled electrical mode causes a fault. Abort or fault releases OE on the same edge, including PC63 fall-through. Reset and disable additionally mask OE combinationally.
* Directed and randomized tests in verify.py reference engine.left, registers.rf and gpio state. test/tb.sv checks write ownership, RAM safety and open-drain behavior on child interfaces.
