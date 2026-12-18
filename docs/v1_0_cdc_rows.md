# v1.0 CDC verify rows — integration batch

Source: D-051, D-054, D-076, D-084, D-087, D-093, D-114, D-115, D-116 and OI-11. These rows make the
already approved architecture testable; they do not change it. Latency values below are observed
in the directed integrated simulation matrix and are not formal or physical upper bounds.

| ID / source | Event and owning domains | Required behavior | Verification and bound |
|---|---|---|---|
| CDC-CTRL / REQ-FUNC-004, 006, 008–012; D-084 | A legal CTRL write completes in `pclk`; the accepted CTRL value and its effect are in `clk_uart`. | A dedicated four-phase request/acknowledge handshake holds the value until acknowledged. Writes while busy are retained and coalesced last-write-wins. TX/RX format and enable behavior changes only at the specified UART-side frame boundary. A STATUS read reports the APB-side pending state consistently with that acceptance rule. | Assert stable payload while request is outstanding, one acceptance per handshake, no early application, and last-write-wins. Measure completion-to-acceptance and completion-to-acknowledgement in each domain: TBD cycles. Exercise UART faster/slower/near-equal and phase offsets. |
| CDC-BAUDDIV / REQ-FUNC-004, 006; D-084, D-115 | A legal BAUDDIV write completes in `pclk`; divisor load is decided in `clk_uart` when both engines are idle. | Separate four-phase handshake; hold the divisor until UART apply acknowledgement returns to PCLK; coalesce in-flight writes last-write-wins. STATUS.BAUD_PEND stays set until that acknowledgement is observed in PCLK (D-115). | Assert payload stability, exactly-once acceptance, and no mid-frame divisor change. Measure write-completion-to-acceptance, load, and acknowledgement bounds in both domains: TBD cycles. Exercise writes during TX, RX, simultaneous TX/RX, idle, and repeated writes while busy. |
| CDC-TX-FIFO / REQ-IF-007; D-029, D-051, D-084 | APB writes push in `pclk`; transmitter pops and observes data/empty in `clk_uart`. | Gray-pointer asynchronous FIFO preserves accepted byte order. A PCLK write that sees local full is dropped and sets TX_OVF, even if a UART pop occurs in the same physical interval (D-029); remote pointer movement clears local full only after synchronization. | Independent scoreboard checks accepted bytes and status. Measure push-visibility-to-UART-empty/data and pop-visibility-to-APB-level bounds: TBD cycles. Test wrap, full, empty, logical boundary overlap, and varied clock ratios/phases. |
| CDC-RX-FIFO / REQ-IF-005, 006, 008–010; D-036, D-051, D-084, D-114 | Receiver pushes byte plus error bits in `clk_uart`; APB reads pop and observes data/empty/level in `pclk`. | Gray-pointer asynchronous FIFO preserves order and error bits. UART-local full decides whether a received byte is stored or dropped; a remote APB read cannot clear full until its pointer synchronizes. D-036's same-cycle exception remains for same-domain events only. | Independent RX frame model and APB read scoreboard check ordering, drop behavior and flags. Measure push-visibility-to-APB-level/data and pop-visibility-to-UART-space bounds: TBD cycles. Test wrap, full/empty, logical boundary overlap, reset during traffic, and varied clock ratios/phases. |
| CDC-TMO-READ / REQ-TIM-002; D-047, D-076, D-084, D-114, D-115, D-116, OI-11 | RXDATA read completes in `pclk`; RX timeout counter is in `clk_uart`. | A depth-16 Gray-pointer async FIFO carries one token per RXDATA read; the UART receiver consumes one token on each UART tick. Sticky source-side overflow and an assertion make finite-capacity loss explicit (D-116). A conservative extra reset remains allowed for a read near the consuming edge. | Prove FIFO ordering/safety under clock-progress assumptions; assert no underflow and sticky overflow on a full push. No no-overflow proof is claimed for all D-075 clock ratios. Measure APB-read-to-UART-restart latency: TBD cycles. Exercise multiple reads before and across UART ticks, empty/nonempty reads, queue full/overflow, and a read near timeout expiry at varied ratios/phases. |
| CDC-RX-PIN / REQ-TIM-003, 004; D-084, D-093 | `uart_rx` is asynchronous to `clk_uart`; the receiver consumes its synchronized value. | Two-flop synchronizer with the approved idle-high reset value; no combinational bypass. RX format, baud tolerance, and timeout behavior remain as specified. | Structural checker identifies the two synchronizer flops and reset value. Simulation sweeps input edge offsets and unrelated clock ratios/phases; compare decoded bytes/errors to independent line model. Record synchronizer-to-consumer observation range: TBD UART cycles. |
| CDC-EVENT / REQ-FUNC-007, 013; REQ-ERR-008; D-084, D-114 | Framing error, parity error, RX_OVR and TX_DONE events originate in `clk_uart`; sticky interrupt status is owned by `pclk`. | Each event class uses a finite counted asynchronous event FIFO. A PCLK pop acknowledges exactly one event and sets the matching sticky bit. A source push while full sets an explicit overflow flag and fires the simulation/formal assertion. D-075 remains any-frequency; no-loss claims apply only when no overflow occurs. | Assert one destination application per queued event; measure source-event-to-APB-set latency and maximum pending backlog: TBD. Stress repeated events while queues are near full, simultaneous event/W1C, FIFO boundaries, reset, and varied clock ratios/phases. Prove no overflow for the tested no-loss envelope; preserve explicit overflow behavior outside it. |
| CDC-RESET / REQ-RST-001, REQ-NF-002; D-001, D-080, D-093 | `presetn` asynchronously asserts reset; `pclk` and `clk_uart` release their domains independently. | One two-flop reset synchronizer per domain. Each domain remains held until its own two rising edges after release; no transfer is accepted until both relevant endpoints can safely participate. FIFO pointers and synchronizer control state reset coherently; datapath arrays remain unreset. | Per-domain assertion and directed phase tests release reset near each clock edge, reset during TX/RX/FIFO activity, and hold each clock stopped across release. Measure release edges and first legal APB/UART events separately. Check no stale transfer, phantom event, overflow, or underflow. |

## Bound ledger

Bounds are intentionally open until measured on integrated RTL as D-087 requires.

| Row | Clock cases | Maximum observed source-to-destination latency | Evidence |
|---|---|---:|---|
| CDC-CTRL | `pclk=10 ns`, `clk_uart=14 ns`, phase 2 ns; 10/6 ns, phase 1 ns; 14/16 ns, phase 3 ns | 323 UART cycles from APB write completion to observed CTRL effect | `build/reports/apb_uart_v1.txt`; test config IDs 5:7:2, 5:3:1, 7:8:3. Includes idle-gated apply while TX is active and a later last-write-wins update. |
| CDC-BAUDDIV | same three clocks/phases | 327 UART cycles from APB write completion to PCLK observing apply acknowledgement | `build/reports/apb_uart_v1.txt`; maximum includes deliberate idle gating and outstanding mailbox writes. |
| CDC-TX-FIFO | same three clocks/phases | 3 UART cycles from APB write to UART-side visibility | `build/reports/apb_uart_v1.txt`; directed integrated data/empty checks. |
| CDC-RX-FIFO | same three clocks/phases | 4 PCLK cycles from receiver push to APB-visible data in the slow PCLK case | `build/reports/apb_uart_v1.txt`; independent RX/APB scoreboard. |
| CDC-RX-PIN | same three clocks/phases | 2 UART cycles for a stable pin level to pass its synchronizer; observed frame-level RX visibility is 3–4 PCLK cycles | RTL two-flop synchronizer plus integrated receiver scoreboards. No metastability MTBF claim. |
| CDC-TMO-READ | same three clocks/phases; six reads queued at divisor 64 | 367 UART cycles from RXDATA completion to its timeout restart in the longest case | `build/reports/apb_uart_v1.txt`; per-instance integrated backlog cover and primitive full-read/overflow test. |
| CDC-EVENT | same three clocks/phases; tested event backlog without overflow | 4 PCLK cycles maximum from source event to sticky APB event in this matrix | `build/reports/apb_uart_v1.txt`; class queues tested for FE and TX_DONE. D-075 remains unbounded; no global no-overflow envelope is claimed. |
| CDC-RESET | asynchronous assert; phase varies independently against both clocks | release after two rising edges in each respective domain | `uart_rst_sync.sv`, `scripts/reset_release.py`, and integrated reset-during-traffic directed test. A complete asynchronous phase sweep remains open. |

### Measured integrated matrix

The testbench reports `ctrl_apply_u`, `baud_apply_u`, `tx_visible_u`, `rx_visible_p`,
`fe_event_p`, and `tmo_restart_u` observations. Results are respectively:

| Periods (ns), phase | CTRL | BAUDDIV | TX FIFO | RX FIFO | FE event | timeout restart |
|---|---:|---:|---:|---:|---:|---:|
| 10 / 14, 2 ns | 323 | 327 | 3 | 4 | 4 | 367 |
| 10 / 6, 1 ns | 317 | 327 | 3 | 3 | 3 | 345 |
| 14 / 16, 3 ns | 322 | 327 | 3 | 3 | 3 | 362 |

These are testbench observation deltas, not protocol guarantees. The periods are three selected
unrelated cases; the phase values are one deterministic phase per ratio, not a full exhaustive
phase sweep. Event-latency values exclude reset and no-overflow is a separate condition.

## Gate trace

- Gate 5–8: dual-clock simulation, assertions, functional coverage, FIFO formal
  safety proof, named clean and must-fail controls, and structural CDC checker.
- Gate 9: reproducible checks and pinned toolchain workflow/image requirements
  from D-010; these do not replace source-bound requirement evidence.
- Gate 10: synthesis/resource review, place-and-route timing at 10 ns on both
  clocks, written CDC/RDC review, and Basys 3 bitstream/programming/capture.
- Gate 11: design review and explicit maturity/gap statement; owner sign-off.
- Gate 12: implementation-specific defense and independent rebuild exercise.

## Open contract review

The RX full-boundary and counted event transport follow owner direction in
D-114. The BAUD_PEND acknowledgement follows D-115. Every-read timeout restart
delivery follows D-116 and uses a finite FIFO with explicit overflow.
The UART clock remains any-frequency; a
finite event FIFO cannot guarantee no overflow under an unbounded source/sink
ratio. RTL must raise the explicit overflow indication, and verification must
prove no overflow for the clock/divisor envelope used for the no-loss claim.

The primitive FIFO and one-class event transport have focused simulation and
must-fail evidence. Top-level integration, event backlog/overflow propagation,
formal checks, and measured row bounds remain open.

## Focused current-source coverage update

At committed source `b824669a10b77aa4cc15e78a70471a3ee8eea98a`, host Verilator 5.050 passed all three integrated clock/phase cases. A public RX malformed-stop frame and two BAUDDIV writes while the mailbox was active hit both previously missing top-level covers. All five top-level covers hit in each case. Full aggregate SVA coverage is 10/15, 11/15 and 11/15, or 32/45 total. The raw report and per-case coverage files are in the private `outputs/v10_host_integrated/b824669a10b77aa4cc15e78a70471a3ee8eea98a/3bc545003594` bundle; its six-file SHA256 manifest verified. These are host simulation results for this commit. Child and timeout cover misses remain to be dispositioned at their own scope. OrbStack transport timed out before a guest probe, so no pinned guest result exists for this commit.

## Current committed-source coverage check

A clean host Verilator 5.050 build from commit `70bf2c256f1234571bfdfb73fb1cded2ebf8f1fb` passed all three integrated clock and phase cases. With `--coverage`, each produced 7/15 SVA cover hits, totaling 21/45. The top-level requirement-linked points at `rtl/apb_uart.sv:175,177,185` hit, while `:179,183` did not. The same two top-level misses occurred in each case. Child cover counters include a collapsed `u_*` FIFO instance, both configuration mailboxes and timeout restart. This is a current-source host result, not a pinned guest result or coverage closure. Raw per-case coverage and the full report are in the private `outputs/v10_integrated_70bf2c` bundle with a verified SHA256 manifest. Diagnose the two top-level misses and named child misses before adding targeted scenarios. The OrbStack command path timed out before the guest run began; no guest verdict exists for this commit.

## Directed coverage snapshot

Historical pinned Verilator 5.050 coverage snapshots from the lost uncommitted tree are listed below. They are leads for this reconstructed branch until matching source and report inputs are established:

| Test | Cover-property hits | Result and limits |
|---|---:|---|
| Async FIFO primitive | 6/6 | Hit for the exercised parameter and clock configurations. |
| Event CDC primitive | 2/2 | Includes ordered delivery and finite-queue overflow behavior. |
| Configuration mailbox primitive | 1/1 | Includes source updates while an acknowledgement is outstanding. |
| Timeout restart primitive | 3/4 | One boundary cover remains unhit; ordering, individual restarts and overflow are directed-checker tested. |
| Integrated top, early snapshot | 8/13 per clock case (24/39 total) | TX-full, RX-overrun, accepted framing error, TX/RX FIFO full/wrap, and CTRL update while busy are hit. |

The 9/9 figure counted only three compiled top-level cover properties across three clock cases in the early snapshot. Later, five requirement-linked top-level covers hit in each case (15/15), while the wider generic aggregate hit 12/15 per case (36/45). The latter includes child counters and two unhit generic points described in `docs/v1_0_blocker_review.md`. These denominators represent different source snapshots and scopes. None is a current-commit coverage verdict. The 36/45 reports and their exact source identity must be recovered or rerun on this branch before coverage closure is claimed. BAUDDIV outstanding and timeout backlog were directed scoreboard scenarios in the early report. Primitive coverage remains separate from integrated-instance coverage. Coverage counters are simulation evidence, not formal proofs.

## Formal and physical CDC review

The qualified local formal backend is OSS CAD Suite 2026-12-15: Yosys 0.72+2 with `read_slang`,
SymbiYosys 0.71, `clk2fflogic`, and Z3. A standalone DEPTH=4 FIFO harness proves bounded pointer
safety and one-bit Gray transitions by 80-step BMC plus k-induction; full and empty cover traces
are reached; a planted pointer invariant fails at its intended assertion. The harness assumes
both clocks advance at least once per six global formal steps, reset releases deterministically,
and neither endpoint requests an operation while its local full/empty flag blocks it. This is
not an ordering/data-integrity proof and does not prove the integrated CDC mailboxes, event FIFOs,
timeout FIFO, overflow handling, or unrestricted D-075 operation. The existing production SVA
uses concurrent sequences not accepted by this backend; those properties remain simulation-only
until a qualified SVA formal frontend or equivalent source-bound formal jobs are added.

Structural evidence: `make cdc-check` on Yosys 0.72 reports 86 PCLK clock pins, 142 UART clock
pins, all 36 named CDC stage flops in their expected domains, and zero violations. Its
`cdc_raw.patch` control is rejected. This check does not prove analog metastability behavior,
placement, synchronizer MTBF, reset recovery/removal, or interconnect timing.

Reset/RDC: `presetn` asynchronously asserts both domain resets; each domain releases after its
own two rising edges. Synchronizer stages reset to the transported signal's idle value (RX pin
high; request, ack, Gray pointers and levels zero); FIFO arrays remain unreset and inaccessible
while empty. RTL reset synchronization does not by itself verify FPGA recovery/removal timing.

Bundled-data mailboxes hold payload from request launch through the full four-phase ack return;
only the request and acknowledgement control levels are synchronized. Physical implementation
must preserve payload setup before destination acceptance and must not constrain the held bus as
an unrelated asynchronous data path without an explicit max-delay/settling review.

Gray pointer buses change one bit per local transfer and pass through two destination flops.
The board constraints must mark both stages for asynchronous-register placement, keep each
source Gray bus bit-to-first-stage delay/skew within one source clock period, and constrain the
first-to-second-stage path for resolution time. The PCLK and UART clocks are asynchronous and
must be declared as such for unrelated cross-domain paths while preserving constraints to each
domain's own flops. The candidate now includes `rtl/board/basys3_uart.xdc`, a Basys 3 top and
sequencer, plus `make board-route`; this does not close those physical obligations. The existing
open-flow route has hold/min-time errors and an inaccurate device delay characterization. Its XDC
parser ignores clock-name/current-design commands, and no validated asynchronous groups, Gray bus
max-delay/skew, bundled-data settling, reset recovery/removal or UART I/O delay constraints are in
evidence. Gate 10 remains blocked pending an approved tool/constraint flow, clean timing diagnostics
and real board capture. The owner reported Mac detection of device ID `0x362d093`, while this
session's `openFPGALoader -b basys3 --detect` could not open the FTDI interface. No programming or
flash operation was attempted.
