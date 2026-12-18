# v1.0 mapped resource budget

Decision D-117 owner-approved the direction to revise OI-14 for v1.0. The
legacy file `scripts/synth_limits.json` remains unchanged;
`scripts/synth_limits_v1.json` is the v1.0 checker input.

## Measured baseline and ceilings

Yosys `synth_xilinx -family xc7 -flatten` maps the `apb_uart` core, including
the generated register package. Total LUT is logic LUTs plus INV plus four
LUT6 per distributed RAM primitive. It is a pre-route estimate, not Vivado
utilization or timing evidence. The source-matched measurements are recorded
in `docs/v1_0_blocker_review.md`.

| DEPTH | Measured LUT total | LUT ceiling | Margin | Measured FF | FF ceiling | Margin |
|---:|---:|---:|---:|---:|---:|---:|
| 16 | 492 | 600 | 108 (21.95%) | 470 | 570 | 100 (21.28%) |
| 256 | 658 | 800 | 142 (21.58%) | 534 | 650 | 116 (21.72%) |

The ceilings round each measured resource up to provide at least 20% headroom
for small v1.0 changes. These are mapped-core ceilings; they do not claim all
board logic is included. Both configurations still require zero block RAM,
FIFO storage in distributed RAM, and zero latches or unmapped cells.

AMD UG474 Table 1 lists the XC7A35T at 20,800 six-input LUTs and 41,600
flip-flops. The measured core consumes 2.37% LUT / 1.13% FF at DEPTH 16 and
3.16% LUT / 1.28% FF at DEPTH 256. The ceilings are 2.88% / 1.37% and
3.85% / 1.56%. This is capacity context only; placement, routing, timing and
board utilization remain separate Gate 10 evidence.

## Focused optimization review

The focused review examined the mapped async FIFO pointer and storage costs.
A prior isolated Gray-only pointer experiment reduced DEPTH 16 FF from 470
to 414 but increased combinational cost and still missed the historical 190
FF limit. Deriving crossing Gray values combinationally from binary state
risks transient CDC glitches; reducing depth or sharing queues changes
accepted traffic/backlog semantics. No RTL optimization was promoted because
the reviewed candidates either had an unfavorable measured result or could
weaken CDC and D-114/D-116 guarantees.

## Validation

`make synth` uses `scripts/synth_limits_v1.json` and runs the source-bound
FIFO-in-flops planted control against `rtl/uart_async_fifo.sv`. Passing the
legacy file explicitly with
`make synth SYNTH_LIMITS=scripts/synth_limits.json` reproduces the v0.1
ceilings without modifying that file.

## Reference

[AMD UG474, Table 1: Artix-7 FPGA CLB resources](https://docs.amd.com/r/en-US/ug474_7Series_CLB/7-Series-FPGA-CLB-Resources?contentId=tirdSQuWvngmLJiyt9ARvw)
