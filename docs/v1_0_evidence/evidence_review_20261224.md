# Gate evidence review — 24 Dec 2026

## UVM

Owner guest archive: `.../outputs/v10_guest_evidence/77e8ee7ed983d54e389f8f25dda9db77810b30f8/9eed844433a6`. Its `SHA256SUMS` verifies `reports.tar`, `run.json`, and `uvm-apb.log`. `run.json` records exact exported source `77e8ee7ed983d54e389f8f25dda9db77810b30f8`, machine `apb-uart-v01`, and target exit `0`. The wrapper log records Verilator 5.050, UVM `uvm-2020-3.2`, and the Makefile's UVM clean/error/reset checks passed.

Executed scope, credited separately:

- clean ordered 16-byte loopback: PASS; zero UVM warnings, errors, and fatals;
- scoreboard plant: PASS attribution; 16 intended RXDATA mismatches, 16 UVM errors, zero fatals;
- invalid APB/error scenario: PASS; zero UVM errors/fatals;
- error-response plant: PASS attribution; one intended PSLVERR mismatch;
- active-reset scenario: PASS; zero UVM errors/fatals;
- reset-read plant: PASS attribution; one intended reset-value mismatch.

This is source/config-bound to `77e8ee7`; later documentation and release-metadata commits do not alter RTL, generated package, testbench, or implementation inputs. It is not full randomized UVM or full requirement coverage.

## Reused source-matched evidence

Board simulation remains the previously hash-bound functional result: startup `55`, external echo `a6`, 12 Setup and 12 Access completions, and named plant detection. Integrated coverage remains raw 35/45 generic coverage with 15/15 requirement-linked covers and separate primitive timeout/FIFO evidence; no denominator change and no overflow relabeled as no-overflow coverage. Formal, CDC, and D-117 resource evidence remain at their documented module/assumption/source scopes. None proves physical timing or CDC.

## Bitstream binding

Implementation-input comparison from `8e32e4b4a04dbbc58056550b5faf141933dbe348` to current review source is empty for `rtl/`, `rdl/gen/`, `rtl/board/`, `scripts/openxc7/`, and `Makefile`. The retained bitstream is therefore reusable for documentation-only commits:

- SHA256 `ecb4b7d100b101f6e9d592a4e35c93b8a16c1d8e788487f018c3a0284b84a292`;
- source `8e32e4b4a04dbbc58056550b5faf141933dbe348`;
- part `xc7a35tcpg236-1`;
- XDC SHA256 `2b49cc60296ff5267c1bfa21a0b20851dc01861868ddc43a005475b4f4de4c89`;
- route-script SHA256 `75b944b6ce5275c3878fc13beabffbd8ae8ffee54508ed9a4d99dc94d19b8a6a`.

## Open gates

Hardware programming/capture, clean cut, hosted workflows, owner evidence review, and publication authorization remain open. The approved Tier 1/2 limitation remains explicit: 112.25 MHz is indicative; target-qualified XC7A35T-1 setup/hold, complete unconstrained-path/DRC, and physical CDC/reset/bundled-data closure are not claimed.
