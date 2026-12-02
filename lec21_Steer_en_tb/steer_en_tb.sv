`timescale 1ns/1ps

// Self-checking testbench for steer_en (datapath + timer + steer_en_SM).
// Run with fast_sim = 1 so the 1.34 sec timer only counts bits [14:0].
module steer_en_tb();

  localparam int TMR_CYCLES = 32768;	// fast_sim timer period

  // load cell stimulus (sum is 0x2A0 unless noted, MIN-HYST = 0x1C0, MIN+HYST = 0x240)
  localparam logic [11:0] BAL_L      = 12'h150, BAL_R      = 12'h150;	// balanced
  localparam logic [11:0] LEAN_L     = 12'h1F0, LEAN_R     = 12'h0B0;	// diff > 1/4 sum, < 15/16 sum
  localparam logic [11:0] STEP_OFF_L = 12'h2A0, STEP_OFF_R = 12'h000;	// diff > 15/16 sum
  localparam logic [11:0] HYST_L     = 12'h100, HYST_R     = 12'h100;	// sum 0x200, inside hysteresis band
  localparam logic [11:0] OFF_L      = 12'h0C0, OFF_R      = 12'h0C0;	// sum 0x180 < MIN-HYST

  logic clk, rst_n;
  logic [11:0] lft_ld, rght_ld;
  logic en_steer, rider_off;

  int errors;

  steer_en #(.fast_sim(1)) iDUT(.*);

  always #10 clk = ~clk;

  // Apply loads and compare the four comparator outputs against a reference model
  task automatic check_datapath(input logic [11:0] lft, input logic [11:0] rght);
    int sum, diff;
    logic exp_gt_min, exp_lt_min, exp_1_4, exp_15_16;
    lft_ld  = lft;
    rght_ld = rght;
    #1;
    sum  = lft + rght;
    diff = (lft > rght) ? lft - rght : rght - lft;
    exp_gt_min = sum > 'h240;
    exp_lt_min = sum < 'h1C0;
    exp_1_4    = diff > sum/4;
    exp_15_16  = diff > sum - sum/16;
    if ({iDUT.sum_gt_min, iDUT.sum_lt_min, iDUT.diff_gt_1_4, iDUT.diff_gt_15_16} !==
        {exp_gt_min, exp_lt_min, exp_1_4, exp_15_16}) begin
      $display("ERROR: datapath lft_ld=%h rght_ld=%h : gt_min=%b lt_min=%b gt_1_4=%b gt_15_16=%b, expected %b %b %b %b",
               lft, rght, iDUT.sum_gt_min, iDUT.sum_lt_min, iDUT.diff_gt_1_4, iDUT.diff_gt_15_16,
               exp_gt_min, exp_lt_min, exp_1_4, exp_15_16);
      errors++;
    end
  endtask

  // All stimulus changes happen right after a negedge
  task automatic set_ld(input logic [11:0] lft, input logic [11:0] rght);
    lft_ld  = lft;
    rght_ld = rght;
  endtask

  // Hold current inputs for n clocks, checking outputs on every negedge
  task automatic hold(input int n, input logic exp_en, input logic exp_off, input string msg);
    repeat (n) begin
      @(negedge clk);
      if (en_steer !== exp_en || rider_off !== exp_off) begin
        $display("ERROR @%0t: %s : en_steer=%b rider_off=%b, expected %b %b",
                 $time, msg, en_steer, rider_off, exp_en, exp_off);
        errors++;
        return;
      end
    end
    $display("PASS: %s", msg);
  endtask

  // Hold current inputs and expect en_steer to rise after one full timer period
  task automatic expect_steer(input string msg);
    int n;
    n = 0;
    do begin
      @(negedge clk);
      n++;
      if (rider_off) begin
        $display("ERROR @%0t: %s : rider_off asserted while waiting for en_steer", $time, msg);
        errors++;
        return;
      end
    end while (!en_steer && n < TMR_CYCLES + 10);

    if (!en_steer) begin
      $display("ERROR @%0t: %s : en_steer never asserted", $time, msg);
      errors++;
    end
    else if (n < TMR_CYCLES - 2 || n > TMR_CYCLES + 2) begin
      $display("ERROR @%0t: %s : en_steer asserted after %0d clocks, expected ~%0d",
               $time, msg, n, TMR_CYCLES);
      errors++;
    end
    else begin
      // en_steer is a Mealy output in the waiting state; let the SM actually
      // transition into the steering state before the caller changes inputs
      @(negedge clk);
      if (en_steer !== 1'b1 || rider_off !== 1'b0) begin
        $display("ERROR @%0t: %s : en_steer did not stay high after transition", $time, msg);
        errors++;
      end
      else
        $display("PASS: %s (en_steer after %0d clocks)", msg, n);
    end
  endtask

  initial begin
    clk = 0;
    rst_n = 0;
    errors = 0;
    lft_ld = 0;
    rght_ld = 0;

    ////////////////////////////////////////////////////////////
    // Datapath checks (SM held in reset, comparators are comb) //
    ////////////////////////////////////////////////////////////
    check_datapath(12'h120, 12'h120);	// sum = MIN+HYST exactly
    check_datapath(12'h121, 12'h120);	// sum = MIN+HYST+1
    check_datapath(12'h0E0, 12'h0E0);	// sum = MIN-HYST exactly
    check_datapath(12'h0E0, 12'h0DF);	// sum = MIN-HYST-1
    check_datapath(HYST_L, HYST_R);
    check_datapath(12'h1A4, 12'h0FC);	// diff = 1/4 sum exactly
    check_datapath(12'h1A5, 12'h0FC);	// diff = 1/4 sum + 1
    check_datapath(12'h28B, 12'h015);	// diff = 15/16 sum exactly
    check_datapath(12'h28C, 12'h014);	// diff = 15/16 sum + 2
    check_datapath(12'h014, 12'h28C);	// same, right side heavier
    check_datapath(12'hFFF, 12'hFFF);	// max sum, needs all 13 bits
    check_datapath(12'hFFF, 12'h000);	// max diff
    check_datapath(12'h000, 12'h000);
    repeat (1000) check_datapath($urandom_range(0, 12'hFFF), $urandom_range(0, 12'hFFF));
    repeat (1000) check_datapath($urandom_range(0, 12'h180), $urandom_range(0, 12'h180));
    if (errors == 0)
      $display("PASS: datapath comparators match reference model");

    //////////////////////////
    // State machine checks //
    //////////////////////////
    set_ld(0, 0);
    @(negedge clk);
    rst_n = 1;
    hold(5, 0, 1, "no rider after reset");

    // weight inside the hysteresis band is not enough to step on; also runs past
    // a full timer period to make sure the free running timer is ignored in IDLE
    set_ld(HYST_L, HYST_R);
    hold(TMR_CYCLES + 100, 0, 1, "weight in hysteresis band does not leave IDLE");

    set_ld(BAL_L, BAL_R);
    expect_steer("balanced rider steps on");

    set_ld(LEAN_L, LEAN_R);
    hold(1000, 1, 0, "lean > 1/4 does not disable steering");

    set_ld(HYST_L, HYST_R);
    hold(1000, 1, 0, "weight in hysteresis band keeps steering enabled");

    set_ld(STEP_OFF_L, STEP_OFF_R);
    hold(100, 0, 0, "diff > 15/16 disables steering, rider still on");

    set_ld(BAL_L, BAL_R);
    expect_steer("rebalanced after stepping-off motion");

    // imbalance while waiting must restart the timer
    set_ld(STEP_OFF_L, STEP_OFF_R);
    hold(1, 0, 0, "back to waiting for balance");
    set_ld(BAL_L, BAL_R);
    hold(TMR_CYCLES/2, 0, 0, "balanced for half the timer period");
    set_ld(LEAN_L, LEAN_R);
    hold(10, 0, 0, "lean > 1/4 while waiting");
    set_ld(BAL_L, BAL_R);
    expect_steer("timer restarted after imbalance while waiting");

    set_ld(OFF_L, OFF_R);
    hold(10, 0, 1, "rider steps off while steering");

    set_ld(BAL_L, BAL_R);
    hold(100, 0, 0, "rider on, waiting for balance");
    set_ld(OFF_L, OFF_R);
    hold(10, 0, 1, "rider steps off while waiting");

    // sum_lt_min has priority over diff_gt_15_16 when steering
    set_ld(BAL_L, BAL_R);
    expect_steer("balanced rider steps on again");
    set_ld(12'h150, 12'h000);
    hold(10, 0, 1, "sum_lt_min wins over diff_gt_15_16");

    if (errors == 0)
      $display("YAHOO! All tests passed!");
    else
      $display("FAILED: %0d error(s)", errors);
    $stop();
  end

endmodule
