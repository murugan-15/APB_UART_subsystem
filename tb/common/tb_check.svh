// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// tb_check.svh: shared self-checking pieces for the directed tests (conventions rule 8).
// Include inside a testbench module. Provides:
//   `TB_CHECK(cond, msg)   count a check; on failure count an error and print "FAIL <time> <msg>" for the first 30
//                          (every failure is counted in the verdict; a mutant run once printed 10 M lines); with
//                          +stop_row=any (make mutants, a row naming no spec row) the run ends at the first failure
//   tb_seed_init()         read +seed=<n> (default 1), print it (conventions section 7); seed 0 runs as
//                          state 1 (xorshift32 has no zero state), so seeds 0 and 1 are the same run
//   tb_async(ns)           wait ns, for stimulus between edges; FAIL if it then lands on a clock edge, where
//                          stimulus and check would share a time step (BUG-004; clock period 10 ns)
//   tb_rand()              the next number of a xorshift32 stream from the seed (same on every simulator)
//   tb_cover(name, n)      a scenario the test must reach: n == 0 is an error
//   tb_finish()            print the verdict: "PASS" with the counts, or "FAIL" and a nonzero exit ($fatal)
// Optional +wave=<file>: dump every signal of the test top to <file>.
// Watchdog: a test that has not finished after +timeout_ns=<n> (default `TB_TIMEOUT_NS, which a test may define
// before the include; 20 ms of simulated time otherwise) fails with
// "FAIL ... watchdog" and exits nonzero, so a DUT that never gives an awaited event fails instead of hanging.

int unsigned tb_checks = 0;
int unsigned tb_errors = 0;
int unsigned tb_state  = 1;

string tb_stop = "";                          // +stop_row=any: end the run at its first counted failure
initial if (!$value$plusargs("stop_row=%s", tb_stop)) tb_stop = "";

`define TB_CHECK(COND, MSG) \
  begin \
    tb_checks = tb_checks + 1; \
    if (!(COND)) begin \
      tb_errors = tb_errors + 1; \
      if (tb_errors <= 30) $display("FAIL %0t %s", $time, MSG); \
      if (tb_stop == "any") begin \
        $display("FAIL %0t first failure: run stopped (+stop_row=any)", $time); \
        $fatal(1, "stop_row"); \
      end \
    end \
  end

`ifndef TB_TIMEOUT_NS
  `define TB_TIMEOUT_NS 64'd20_000_000
`endif

initial begin : tb_watchdog
  longint unsigned limit_ns;
  if (!$value$plusargs("timeout_ns=%d", limit_ns)) limit_ns = `TB_TIMEOUT_NS;
  #(limit_ns * 1ns);
  $display("FAIL %0t watchdog: the test did not finish within %0d ns", $time, limit_ns);
  $fatal(1, "watchdog");
end

task automatic tb_seed_init();
  string wave;
  int unsigned seed;
  if (!$value$plusargs("seed=%d", seed)) seed = 1;
  tb_state = (seed == 0) ? 1 : seed;            // xorshift32 has no zero state
  $display("SEED %0d (state %0d)", seed, tb_state);
  if ($value$plusargs("wave=%s", wave)) begin
    $dumpfile(wave);
    $dumpvars(0);
  end
endtask

localparam longint TB_HALF_PS = 5000;          // half of the 10 ns clock period of every directed test

task automatic tb_async(input realtime ns);
  longint t_ps;
  #(ns);
  t_ps = longint'($realtime * 1000.0);
  `TB_CHECK(t_ps % TB_HALF_PS != 0, $sformatf("asynchronous stimulus on a clock edge at %0t", $time))
endtask

`ifdef TB_BUILD_TWIN
  initial tb_build_twin_undeclared = 1'b1;      // planted: must not build (make mutants expects NOT-RUN, BUG-003)
`endif

function automatic int unsigned tb_rand();
  tb_state = tb_state ^ (tb_state << 13);
  tb_state = tb_state ^ (tb_state >> 17);
  tb_state = tb_state ^ (tb_state << 5);
  tb_rand  = tb_state;
endfunction

task automatic tb_cover(input string name, input int unsigned n);   // never stops the run (+stop_row)
  $display("COVER %-48s %0d", name, n);
  tb_checks = tb_checks + 1;
  if (n == 0) begin
    tb_errors = tb_errors + 1;
    $display("FAIL %0t scenario not reached: %s", $time, name);
  end
endtask

task automatic tb_finish();
  if (tb_errors == 0 && tb_checks != 0) begin
    $display("PASS %0d checks", tb_checks);
    $finish;
  end else begin
    $display("FAIL %0d of %0d checks failed", tb_errors, tb_checks);
    $fatal(1, "test failed");
  end
endtask
