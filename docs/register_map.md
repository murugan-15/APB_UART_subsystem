<!---
Markdown description for SystemRDL register map.

Don't override. Generated from: uart_regs
  - rdl/uart_regs.rdl
-->

## uart_regs address map

- Absolute Address: 0x0
- Base Offset: 0x0
- Size: 0x20

<p>Registers of the APB UART. 32-bit registers on a 4-byte stride; offsets as in the seed map (A-02).</p>

|Offset|Identifier|       Name      |
|------|----------|-----------------|
| 0x00 |  TXDATA  |  Transmit data  |
| 0x04 |  RXDATA  |   Receive data  |
| 0x08 |  STATUS  |      Status     |
| 0x0C |   CTRL   |     Control     |
| 0x10 |  BAUDDIV |   Baud divisor  |
| 0x14 |  INT_EN  | Interrupt enable|
| 0x18 |INT_STATUS| Interrupt status|
| 0x1C |  VERSION |Version and build|

### TXDATA register

- Absolute Address: 0x0
- Base Offset: 0x0
- Size: 0x4

<p>A write pushes DATA into the TX FIFO; with the TX FIFO full the byte is dropped and INT_STATUS.TX_OVF is set (D-025, D-029). Write-only: a read gets PSLVERR (D-030).</p>

|Bits|Identifier|Access|Reset|Name|
|----|----------|------|-----|----|
| 7:0|   DATA   |   w  |  —  |  — |

#### DATA field

<p>Byte to transmit.</p>

### RXDATA register

- Absolute Address: 0x4
- Base Offset: 0x4
- Size: 0x4

<p>A read pops the head of the RX FIFO and returns it with its error bits; with the RX FIFO empty it returns 0 and pops nothing (D-026). Read-only: a write gets PSLVERR (D-027).</p>

|Bits|Identifier|Access|Reset|Name|
|----|----------|------|-----|----|
| 7:0|   DATA   |   r  |  —  |  — |
|  8 |    FE    |   r  |  —  |  — |
|  9 |    PE    |   r  |  —  |  — |

#### DATA field

<p>Received byte.</p>

#### FE field

<p>Framing error of this byte: its first stop bit was sampled 0 (D-041, D-062).</p>

#### PE field

<p>Parity error of this byte (D-041).</p>

### STATUS register

- Absolute Address: 0x8
- Base Offset: 0x8
- Size: 0x4

<p>Live flags; read-only, a read has no side effect, a write gets PSLVERR (D-033, D-027).</p>

|Bits|Identifier|Access|Reset|Name|
|----|----------|------|-----|----|
|  0 | TX_EMPTY |   r  | 0x1 |  — |
|  1 |  TX_FULL |   r  | 0x0 |  — |
|  2 | RX_EMPTY |   r  | 0x1 |  — |
|  3 |  RX_FULL |   r  | 0x0 |  — |
|  4 |  TX_IDLE |   r  | 0x1 |  — |
|  5 | BAUD_PEND|   r  | 0x0 |  — |

#### TX_EMPTY field

<p>TX FIFO empty flag (level 0).</p>

#### TX_FULL field

<p>TX FIFO full flag (level DEPTH).</p>

#### RX_EMPTY field

<p>RX FIFO empty flag (level 0).</p>

#### RX_FULL field

<p>RX FIFO full flag (level DEPTH).</p>

#### TX_IDLE field

<p>1 when the TX FIFO is empty and the transmitter state machine is in IDLE: every byte the TX FIFO accepted has been sent (D-071).</p>

#### BAUD_PEND field

<p>1 while a written BAUDDIV value waits for both state machines to be in IDLE (D-045, D-060).</p>

### CTRL register

- Absolute Address: 0xC
- Base Offset: 0xC
- Size: 0x4

<p>Enables, frame format, RX threshold and loopback (D-050). A frame-format change applies from the next frame in each direction (D-065).</p>

|Bits|Identifier|Access|Reset|Name|
|----|----------|------|-----|----|
|  0 |   TX_EN  |  rw  | 0x0 |  — |
|  1 |   RX_EN  |  rw  | 0x0 |  — |
|  2 | PARITY_EN|  rw  | 0x0 |  — |
|  3 |PARITY_ODD|  rw  | 0x0 |  — |
|  4 |   STOP2  |  rw  | 0x0 |  — |
|  5 | LOOPBACK |  rw  | 0x0 |  — |
|16:8|  RX_THR  |  rw  | 0x1 |  — |

#### TX_EN field

<p>Transmitter enable. With 0, TXDATA writes still fill the TX FIFO and no new frame starts (D-050).</p>

#### RX_EN field

<p>Receiver enable. With 0, no new frame is received; RXDATA reads still drain the RX FIFO (D-050).</p>

#### PARITY_EN field

<p>Parity bit sent and checked.</p>

#### PARITY_ODD field

<p>Odd parity when 1, even when 0; no effect while PARITY_EN is 0 (reset value D-071).</p>

#### STOP2 field

<p>Two stop bits sent when 1; the receiver checks the first only (D-062).</p>

#### LOOPBACK field

<p>Internal loopback (D-052). Before v1.0 it reads 0 and a write of 1 gets PSLVERR (D-057).</p>

#### RX_THR field

<p>RX threshold, 1 to DEPTH; a write of 0 or above DEPTH gets PSLVERR and stores no field (D-048). 9 bits hold DEPTH 256 (D-040).</p>

### BAUDDIV register

- Absolute Address: 0x10
- Base Offset: 0x10
- Size: 0x4

<p>One 16x tick every DIV cycles. A written value takes effect when both state machines are in IDLE (D-045); a read returns the last written value (REQ-FUNC-005). A write of 0 gets PSLVERR and is not stored (D-044).</p>

|Bits|Identifier|Access|Reset|Name|
|----|----------|------|-----|----|
|15:0|    DIV   |  rw  | 0x36|  — |

#### DIV field

<p>Divisor; reset 54 gives 115200 at PCLK 100 MHz (D-071, scripts/baud_tolerance.py).</p>

### INT_EN register

- Absolute Address: 0x14
- Base Offset: 0x14
- Size: 0x4

<p>One enable per interrupt source, at the bit of that source in INT_STATUS (D-046, D-071); all 0 at reset (D-058).</p>

|Bits|Identifier|Access|Reset|Name|
|----|----------|------|-----|----|
|  0 | TX_EMPTY |  rw  | 0x0 |  — |
|  1 |  RX_THR  |  rw  | 0x0 |  — |
|  2 |RX_TIMEOUT|  rw  | 0x0 |  — |
|  3 |  TX_OVF  |  rw  | 0x0 |  — |
|  4 |  RX_OVR  |  rw  | 0x0 |  — |
|  5 |    FE    |  rw  | 0x0 |  — |
|  6 |    PE    |  rw  | 0x0 |  — |
|  7 |  TX_DONE |  rw  | 0x0 |  — |

#### TX_EMPTY field

<p>Enable for TX FIFO empty.</p>

#### RX_THR field

<p>Enable for RX level at or above RX_THR.</p>

#### RX_TIMEOUT field

<p>Enable for the RX timeout.</p>

#### TX_OVF field

<p>Enable for TX_OVF.</p>

#### RX_OVR field

<p>Enable for RX_OVR.</p>

#### FE field

<p>Enable for the framing error event.</p>

#### PE field

<p>Enable for the parity error event.</p>

#### TX_DONE field

<p>Enable for TX_DONE.</p>

### INT_STATUS register

- Absolute Address: 0x18
- Base Offset: 0x18
- Size: 0x4

<p>Bits [2:0] read the live sources and ignore writes; bits [7:3] are sticky events, cleared by a write of 1 (D-043); a set by a source other than the APB in the cycle of the clear wins (D-042, D-049). A read has no side effect. irq is the OR, over every bit, of that bit AND its INT_EN bit (D-046).</p>

|Bits|Identifier|  Access |Reset|Name|
|----|----------|---------|-----|----|
|  0 | TX_EMPTY |    r    | 0x1 |  — |
|  1 |  RX_THR  |    r    | 0x0 |  — |
|  2 |RX_TIMEOUT|    r    | 0x0 |  — |
|  3 |  TX_OVF  |rw, woclr| 0x0 |  — |
|  4 |  RX_OVR  |rw, woclr| 0x0 |  — |
|  5 |    FE    |rw, woclr| 0x0 |  — |
|  6 |    PE    |rw, woclr| 0x0 |  — |
|  7 |  TX_DONE |rw, woclr| 0x0 |  — |

#### TX_EMPTY field

<p>Live: the TX FIFO empty flag.</p>

#### RX_THR field

<p>Live: RX level at or above CTRL.RX_THR (D-048).</p>

#### RX_TIMEOUT field

<p>Live: the RX timeout condition (D-047, D-061).</p>

#### TX_OVF field

<p>A TXDATA write met a full TX FIFO (D-019, D-025).</p>

#### RX_OVR field

<p>A received byte was dropped by an overrun (D-039, D-063).</p>

#### FE field

<p>A byte with a framing error was stored (D-041).</p>

#### PE field

<p>A byte with a parity error was stored (D-041).</p>

#### TX_DONE field

<p>The last stop bit was sent with the TX FIFO empty (D-020).</p>

### VERSION register

- Absolute Address: 0x1C
- Base Offset: 0x1C
- Size: 0x4

<p>Identifies the block, its release and its FIFO depth; constant, read-only, a read has no side effect, a write gets PSLVERR and changes nothing (D-104, D-030, D-033).</p>

| Bits|Identifier|Access|Reset|Name|
|-----|----------|------|-----|----|
| 7:0 |   MINOR  |   r  | 0x1 |  — |
| 15:8|   MAJOR  |   r  | 0x0 |  — |
|19:16|DEPTH_LOG2|   r  | 0x4 |  — |
|31:24|    ID    |   r  | 0x55|  — |

#### MINOR field

<p>Release minor number; the cut's name gives MAJOR.MINOR (D-104, D-101).</p>

#### MAJOR field

<p>Release major number (D-104).</p>

#### DEPTH_LOG2 field

<p>log2 of DEPTH, the depth of both FIFOs: 2 to 8 for DEPTH 4 to 256 (REQ-PAR-001); reset value for the default DEPTH 16 (D-104).</p>

#### ID field

<p>Block identifier, 0x55 (D-104).</p>
