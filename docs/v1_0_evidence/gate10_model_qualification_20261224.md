# Gate 10 model qualification and release-scope decision

Checkpoint: 2026-12-24 18:20 IST. Source at investigation start: `73c5d95a5b8938d17356e0d24b6828a6fda3dff1`, clean. Deadline: 2026-12-26 18:11:32 IST. Final 18-hour reserve starts 2026-12-26 00:11:32 IST.

## Bounded model investigation

Installed package: `v10_gate10_tools/openxc7_20261221`, native `darwin-arm64`; `BUILD-INFO.json` identifies openXC7 distribution build `98744d5bf6dd3118dc48746a350fbf5b004cbca7`, nextpnr-xilinx revision `8f0c49025bb890664169a4ed5527a95040b012de`, Project X-Ray database revision `8d6875ce04dbc9917aae791811e2fa4a72217ab4`, generated chip database, and chipdb id `c7da6dc2a81e0256`.

Local database evidence:

- `share/nextpnr/external/prjxray-db/artix7/mapping/devices.yaml:6-9` maps `xc7a50t` to fabric `xc7a50t` and `xc7a35t` to fabric `xc7a50t`.
- `artix7/xc7a35tcpg236-1/part.yaml:2` has the correct Basys 3 IDCODE `0x362d093`; the corresponding `xc7a50tcpg236-1/part.yaml` has `0x362c093`. The geometry is shared while the package identity/IDCODE remains part-specific.
- The exact target database integrity test passed with `nextpnr-xilinx --device xc7a35tcpg236-1 --test`.
- The installed Artix-7 timing directory contains generic tile SDF files such as `slicel.sdf`, `slicem.sdf`, `CLBLL_L.sdf`, and clock/BRAM tile SDFs. No target-specific `xc7a35t` or speed-grade `-1` timing table is present in the timing directory.
- The exact-source route log reports `clock-tree: no clock delays measured for xc7a50t` and `bram-place: no clock delays measured for xc7a50t`. This is the direct reason the previous 112.25 MHz result cannot be accepted as target-valid signoff.

Upstream qualification evidence:

- The openXC7 release documentation describes support by full part while mapping each part to a base-part/fabric; it gives `xc7a35tcsg324-1` as a normal invocation and states that the generated report is timing/utilization JSON: [openXC7 release README](https://github.com/cavearr/toolchain-openxc7-releases/blob/main/README.md).
- The upstream discussion explicitly describes the `xc7a35t` database as mapped onto the `xc7a50t` fabric and says the openXC7 timing report requires calibration against Vivado or Project X-Ray timing data: [openXC7 Xilinx flow discussion](https://github.com/pmnmalo/Silinx/issues/2305).
- A current openXC7 integration note states that openXC7 Fmax and Vivado Fmax are produced by different timing models and are not directly comparable; it also reports that nextpnr does not provide Vivado-equivalent hold repair/signoff: [openXC7 integration notes](https://github.com/filmil/bazel_rules_openxc7/blob/main/integration/bench/NOTES.md).

## Qualification verdict

The `xc7a50t` label is a documented shared-fabric mapping applicable to the exact `xc7a35tcpg236-1` database for placement, routing geometry, and bitstream generation. It is not evidence that the timing model is characterized for the Basys 3 XC7A35T speed-grade `-1`. The target-valid timing model remains UNPROVED.

Supported/observed checks from this flow:

- exact device/database selection and database integrity: PASS;
- XDC pin parsing and a derived 100 MHz clock constraint: observed, with unsupported XDC options reported;
- setup timing on routed nets: reported as Fmax and critical paths;
- routed min-delay/hold analysis: the tool can emit hold diagnostics and attempted hold-fix; “no hold violations to fix” is not a complete signoff record;
- routing legality/placement legality: nextpnr completed with 0 errors for this run;
- bitstream conversion: PASS after correcting the database root.

Absent or insufficient for project acceptance:

- target-specific speed-grade timing qualification for XC7A35T;
- complete unconstrained-endpoint report/count for both 100 MHz domains;
- proof that every flop in each required clock domain has the intended constraint;
- Vivado-equivalent DRC/methodology checks;
- physical CDC/reset/bundled-data constraints and signoff;
- independent hold closure evidence beyond the open-flow diagnostic.

## Owner decision record — APPROVED 24 Dec 2026

### Proposed Tier 1/2 scope

If approved, the release may claim: source-bound Yosys resource evidence; source-bound openXC7 placement, routing, indicative setup/hold diagnostics, and bitstream generation for `xc7a35tcpg236-1`; and an experimental Basys 3 SRAM-only functional demonstration if separately captured. It must explicitly exclude worst-case XC7A35T setup/hold closure, target-valid unconstrained-path closure, Vivado DRC/methodology signoff, and physical CDC/reset/bundled-data timing closure. The openXC7 112.25 MHz number must be labeled indicative, not a signoff Fmax.

### Requirement compatibility

D-003 allows a staged release carrying only claims supported by evidence and says unavailable external dependencies ship with a stated limitation. D-035 explicitly permits v1.0 to state timing as Tier 1/2 indicative when Tier 3 is unavailable. However, `REQ-NF-003` still states the timing requirement and requires a timing script report with no failing path and clock constraints applied to every domain; it does not silently waive target validity. Therefore this proposal is a transparent limitation/amendment decision, not an automatic closure of REQ-NF-003.

### Closure evidence required later

The limitation would close only with a target-qualified timing model/report that covers setup and hold, unconstrained endpoints, clock coverage, routing legality, DRC/methodology, and the reviewed physical CDC/reset/bundled-data obligations; or with Tier 3 Vivado implementation evidence against the exact source, XDC, and part. A functional hardware capture alone does not close these obligations.

### Recorded owner decision

On 24 Dec 2026 the owner explicitly approved the proposed Tier 1/2 release scope above, including its exclusions, under D-003 and D-035. This approval is a release-scope limitation, not a pass or waiver of `REQ-NF-003`; the full timing requirement remains open and must be visibly reported as such. It does not authorize board programming or publication. Concrete bitstream programming requires separate owner approval, and publication requires evidence review and publication authorization.

### Decision status

`APPROVED TIER 1/2 LIMITED SCOPE; FULL TIMING QUALIFICATION OPEN`. The release must not describe 112.25 MHz as signoff Fmax and must exclude target-qualified XC7A35T-1 setup/hold, complete unconstrained-path/DRC, and physical CDC/reset/bundled-data timing closure.
