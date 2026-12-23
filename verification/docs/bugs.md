# ProtocolForge Verification — Bug Log

Record every case where the RTL disagrees with `docs/info.md` or `docs/spec.md`.
Do **not** alter `pf_ref_model.svh` to mask an RTL bug.

| ID | Date | Sim / Seed | Test | Time | Expected | Actual | Spec Ref | Status |
|---|---|---|---|---|---|---|---|---|
| — | — | — | — | — | No bugs logged yet (awaiting server Questa/VCS run) | — | — | Open |

## Resolved Pre-Run Observations (Updated by User in RTL)
- `src/host_spi.v:28,73`: Added `idle_frame = !occupied && !busy` and gated `0x12` MISO preload with `idle_frame` (previously omitted `!busy`).
- `src/tt_um_mohanapriyan_protocolforge.v:15`: Updated `ena` comment to document immediate OE masking and synchronous reset.
- `src/host_spi.v:65`: Added comment explaining `count` saturation at 49.
