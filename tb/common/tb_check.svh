// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// tb_check.svh: shared self-checking pieces for the directed tests (conventions rule 8).
// Include inside a testbench module. Provides:
//   `TB_CHECK(cond, msg)   count a check; on failure print "FAIL <time> <msg>" and count an error
//   tb_seed_init()         read +seed=<n> (default 1), print it (conventions section 7)
//   tb_rand()              the next number of a xorshift32 stream from the seed (same on every simulator)
//   tb_cover(name, n)      a scenario the test must reach: n == 0 is an error
//   tb_finish()            print the verdict: "PASS" with the counts, or "FAIL" and a nonzero exit ($fatal)
// Optional +wave=<file>: dump every signal of the test top to <file>.

int unsigned tb_checks = 0;
int unsigned tb_errors = 0;
int unsigned tb_state  = 1;

`define TB_CHECK(COND, MSG) \
  begin \
    tb_checks = tb_checks + 1; \
    if (!(COND)) begin \
      tb_errors = tb_errors + 1; \
      $display("FAIL %0t %s", $time, MSG); \
    end \
  end

task automatic tb_seed_init();
  string wave;
  int unsigned seed;
  if (!$value$plusargs("seed=%d", seed)) seed = 1;
  if (seed == 0) seed = 1;                      // xorshift32 has no zero state
  tb_state = seed;
  $display("SEED %0d", seed);
  if ($value$plusargs("wave=%s", wave)) begin
    $dumpfile(wave);
    $dumpvars(0);
  end
endtask

function automatic int unsigned tb_rand();
  tb_state = tb_state ^ (tb_state << 13);
  tb_state = tb_state ^ (tb_state >> 17);
  tb_state = tb_state ^ (tb_state << 5);
  tb_rand  = tb_state;
endfunction

task automatic tb_cover(input string name, input int unsigned n);
  $display("COVER %-48s %0d", name, n);
  `TB_CHECK(n != 0, $sformatf("scenario not reached: %s", name))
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
