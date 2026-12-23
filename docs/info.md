## How it works

Host SCK, MOSI and active-low CS use UI0–2. UO0–5 are MISO, ready, busy, done, fault and sticky host error. Leave UI3–7 low. UO6–7 are zero. GPIO0–7 map to UIO0–7. Keep CS high and SCK low through reset. Hold reset low across at least two rising edges. Reset or disabled ena immediately gates off OE and synchronously clears state including validity. CS high masks MISO immediately. Other serial signals and pad samples pass through two flip-flops. At 20 MHz use mode 0, MSB first, at most 1 MHz, 50% duty, and ≥200 ns CS setup, hold and gap.

Status snapshots on the falling SCK edge after the command byte. Register reads snapshot after the address byte. Commands begun busy are rejected even if execution finishes mid-frame, except status and abort. Abort reports fault 04 even when idle. Invalid START sets host error. Fetching a hole during execution faults 01. HALT retains the last pin configuration. Clear status does not change pins or RAM. Changing OD on an enabled pin faults 02. Disable the affected OE first. A legal final instruction at PC63 performs its operation before a fall-through fault releases outputs.

## How to test

Run verify.py from the project root. The test/model.py oracle checks issue, waits and fault paths. Random programs use fixed inputs. Directed cases vary raw pad levels through a two-stage sampling model, abort and reset during waits, and exercise invalid fetches. Tests compare PC, all registers, GPIO latches, remaining delay, busy, done and fault code on every modeled edge. Seed 20261223. Directed checks separately cover host framing, truncation and overflow, invalid addresses, reset during frame and TX, abort, invalidated memory, illegal bits for all opcodes, final sample success and PC63. Host phase sweep moves CS and SCK over 48 offsets in a 50 ns cycle, excluding coincident sampling. Digital simulation cannot validate metastability.

| Image | Inputs before START | Outputs and timing |
|---|---|---|
| tx9600 / tx115200 | R0 data | GPIO0 idle high, 8N1 LSB first, 2083 / 174 clocks per bit. R0 consumed |
| rx9600 / rx115200 | GPIO1 idle high then start | R1 byte. Start timeout 200000 samples. Bad start or stop gives 81 hex |
| spi100000 / spi1000000 | R0 data, GPIO2 MISO | R1 reply. GPIO0 clock, 1 MOSI, 3 CS_N. 100 / 10 clocks per half period, first CS setup one tick shorter, MISO sampled four clocks after rising |
| i2cwrite / i2cread | R0 = address × 2 + direction (0 write, 1 read), R1 write byte | R2 zero on success or one on target NACK. R1 receives read byte. Controller NACKs final read byte |

R7 is scratch. Check DONE without FAULT or HOST_ERR before using results. I²C waits up to 2000 samples per released SCL and for initial SDA. Nominal high and low phases each exceed 100 ticks including instruction overhead. Test target uses wired AND, address 0x50, ACK, address/data NACK, final controller NACK, stretching and stuck SCL. Single byte only. No repeated START, arbitration or bus recovery. Timeout releases both lines.

## External hardware

Separate host and target buses. Use external pull-ups on I²C GPIO0 SCL and GPIO1 SDA appropriate to the board I/O supply and bus capacitance. For UART provide an idle-high bias on RX and on TX during reloading if required. For SPI bias target CS high while pins are released. Simulation uses ideal digital levels. No analog rise time, baud drift sweep, exhaustive state coverage or hardware interoperability is claimed.
