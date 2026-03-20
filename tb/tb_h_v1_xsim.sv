// ============================================================================
// Testbench for H_v1 Coprocessor — Vivado xsim compatible
// Tests all 4 algorithms: ML-KEM, ML-DSA, HQC, SLH-DSA/Keccak
//
// Adapted from tb_h_v1.sv for xsim compatibility:
//   - Uses $dumpfile/$dumpvars for waveform generation
//   - Proper timescale declaration
//   - Clean test reporting with summary
// ============================================================================
`timescale 1ns / 1ps

module tb_h_v1_xsim;

  // -----------------------------------------------------------------------
  // Clock and reset
  // -----------------------------------------------------------------------
  reg clk, rst_n;
  initial clk = 0;
  always #5 clk = ~clk;

  // -----------------------------------------------------------------------
  // CVXIF signals
  // -----------------------------------------------------------------------
  reg         x_issue_valid;
  wire        x_issue_ready;
  reg  [31:0] x_issue_req_instr;
  reg  [31:0] x_issue_req_rs1;
  reg  [31:0] x_issue_req_rs2;
  wire        x_issue_resp_accept;

  wire        x_result_valid;
  reg         x_result_ready;
  wire [31:0] x_result_data;

  reg         x_commit_valid;

  // -----------------------------------------------------------------------
  // DUT — include package defines via relative path for xsim
  // -----------------------------------------------------------------------
  h_v1_coprocessor_top dut (
    .clk_i                (clk),
    .rst_ni               (rst_n),
    .x_issue_valid_i      (x_issue_valid),
    .x_issue_ready_o      (x_issue_ready),
    .x_issue_req_instr_i  (x_issue_req_instr),
    .x_issue_req_rs1_i    (x_issue_req_rs1),
    .x_issue_req_rs2_i    (x_issue_req_rs2),
    .x_issue_resp_accept_o(x_issue_resp_accept),
    .x_result_valid_o     (x_result_valid),
    .x_result_ready_i     (x_result_ready),
    .x_result_data_o      (x_result_data),
    .x_commit_valid_i     (x_commit_valid)
  );

  // -----------------------------------------------------------------------
  // VCD waveform dump (xsim compatible)
  // -----------------------------------------------------------------------
  initial begin
    $dumpfile("h_v1_xsim.vcd");
    $dumpvars(0, tb_h_v1_xsim);
  end

  // -----------------------------------------------------------------------
  // Instruction builder — same encoding as RTL
  // {3'b000, funct7_lo[3:0], rs2[4:0], rs1[4:0], funct3[2:0], rd[4:0], 7'b1111011}
  // -----------------------------------------------------------------------
  function [31:0] build_instr;
    input [2:0] funct3;
    input [3:0] funct7_lo;
    reg [31:0] instr;
    begin
      instr = 32'd0;
      instr[6:0]   = 7'b1111011;
      instr[14:12] = funct3;
      instr[28:25] = funct7_lo;
      build_instr  = instr;
    end
  endfunction

  // -----------------------------------------------------------------------
  // Test counters
  // -----------------------------------------------------------------------
  integer pass_count, fail_count;
  reg [31:0] result_val;

  // -----------------------------------------------------------------------
  // CVXIF issue-result task
  // FSM: IDLE(000) -> ISE_RESULT(011) -> RESULT_READY(101) -> IDLE(000)
  // -----------------------------------------------------------------------
  task cvxif_execute;
    input  [31:0] instr;
    input  [31:0] rs1;
    input  [31:0] rs2;
    begin
      // Set up issue signals on negedge
      @(negedge clk);
      x_issue_valid     = 1'b1;
      x_issue_req_instr = instr;
      x_issue_req_rs1   = rs1;
      x_issue_req_rs2   = rs2;

      // Posedge 1: IDLE -> ISE_RESULT
      @(posedge clk);

      // Deassert issue on negedge
      @(negedge clk);
      x_issue_valid = 1'b0;

      // Posedge 2: ISE_RESULT -> RESULT_READY (result_reg captured)
      @(posedge clk);

      // Posedge 3: RESULT_READY now active, result_valid=1
      @(posedge clk);
      #1;
      result_val = x_result_data;

      // Assert result_ready on negedge to complete handshake
      @(negedge clk);
      x_result_ready = 1'b1;

      // Posedge 4: FSM sees result_ready, transitions RESULT_READY -> IDLE
      @(posedge clk);

      // Deassert result_ready and do commit
      @(negedge clk);
      x_result_ready = 1'b0;
      x_commit_valid = 1'b1;

      @(posedge clk);
      @(negedge clk);
      x_commit_valid = 1'b0;

      // Wait for settle
      @(posedge clk);
    end
  endtask

  task check_result;
    input [255:0] test_name;
    input [31:0] got;
    input [31:0] expected;
    begin
      if (got === expected) begin
        $display("[PASS] %0s: got=0x%08X", test_name, got);
        pass_count = pass_count + 1;
      end else begin
        $display("[FAIL] %0s: got=0x%08X expected=0x%08X", test_name, got, expected);
        fail_count = fail_count + 1;
      end
    end
  endtask

  // -----------------------------------------------------------------------
  // Main test sequence — 15 tests covering all ISE groups
  // -----------------------------------------------------------------------
  initial begin
    pass_count = 0;
    fail_count = 0;

    x_issue_valid     = 0;
    x_issue_req_instr = 0;
    x_issue_req_rs1   = 0;
    x_issue_req_rs2   = 0;
    x_result_ready    = 0;
    x_commit_valid    = 0;

    rst_n = 0;
    repeat(5) @(posedge clk);
    rst_n = 1;
    repeat(2) @(posedge clk);

    $display("============================================================");
    $display(" H_v1 HORCRUX ISE Testbench (xsim)");
    $display("============================================================");

    // ----- ML-KEM Tests -----
    $display("\n--- ML-KEM Tests ---");

    // Test 1: Barrett_K(5000) = 5000 mod 3329 = 1671
    cvxif_execute(build_instr(3'b001, 4'd0), 32'd5000, 32'd0);
    check_result("Barrett_K(5000)", result_val, 32'd1671);

    // Test 2: Mont_K(65536, 0)
    cvxif_execute(build_instr(3'b001, 4'd2), 32'd65536, 32'd0);
    check_result("Mont_K(65536)", result_val, 32'd1);

    // Test 3: CBD2_1(0x03) = popcount-based noise sample
    cvxif_execute(build_instr(3'b100, 4'd4), 32'h0000_0003, 32'd0);
    check_result("CBD2_1(0x03)", result_val, 32'd2);

    // Test 4: COMPRESS_1(1000) = compress(1000, d=4)
    cvxif_execute(build_instr(3'b101, 4'd0), 32'd1000, 32'd0);
    check_result("COMPRESS_1(1000)", result_val, 32'd5);

    // Test 5: KARATS_1(3, 5) = carryless multiply
    cvxif_execute(build_instr(3'b010, 4'd0), 32'd3, 32'd5);
    check_result("KARATS_1(3,5)", result_val, 32'h0000_000F);

    // ----- ML-DSA Tests -----
    $display("\n--- ML-DSA Tests ---");

    // Test 6: Barrett_D(1000000) = 1000000 mod 8380417
    cvxif_execute(build_instr(3'b001, 4'd1), 32'd1000000, 32'd0);
    check_result("Barrett_D(1000000)", result_val, 32'd1000000);

    // Test 7: Mont_D(0, 1)
    cvxif_execute(build_instr(3'b001, 4'd3), 32'd0, 32'd1);
    check_result("Mont_D(0,1)", result_val, 32'd1);

    // Test 8: CBD3_1(0x15)
    cvxif_execute(build_instr(3'b100, 4'd0), 32'h0000_0015, 32'd0);
    check_result("CBD3_1(0x15)", result_val, 32'd1);

    // ----- HQC Tests -----
    $display("\n--- HQC Tests ---");

    // Test 9: GF_CLMUL_1(0x0B, 0x03)
    cvxif_execute(build_instr(3'b011, 4'd0), 32'h0000_000B, 32'h0000_0003);
    check_result("GF_CLMUL_1(0x0B,0x03)", result_val, 32'h0000_0005);

    // Test 10: KARATS_2(2, 1)
    cvxif_execute(build_instr(3'b010, 4'd1), 32'd2, 32'd1);
    check_result("KARATS_2(2,1)", result_val, 32'd2);

    // ----- SLH-DSA / Keccak Tests -----
    $display("\n--- SLH-DSA / Keccak Tests ---");

    // Test 11: SET_C(0xDEADBEEF) — load acc_c
    cvxif_execute(build_instr(3'b000, 4'd0), 32'hDEAD_BEEF, 32'd0);
    check_result("SET_C(0xDEADBEEF)", result_val, 32'hDEAD_BEEF);

    // Test 12: BCOP32_AB(0x12345678, 0xAAAAAAAA) — chi step
    cvxif_execute(build_instr(3'b000, 4'd1), 32'h1234_5678, 32'hAAAA_AAAA);
    check_result("BCOP32_AB", result_val, 32'h4631_423D);

    // Test 13: XOR3(0x11111111, 0x22222222) — theta step (acc_c still 0xDEADBEEF)
    cvxif_execute(build_instr(3'b000, 4'd5), 32'h1111_1111, 32'h2222_2222);
    check_result("XOR3", result_val, 32'hED9E_8DDC);

    // Test 14: REJ_UNIFORM(0x100000)
    cvxif_execute(build_instr(3'b101, 4'd4), 32'h0010_0000, 32'd0);
    check_result("REJ_UNIFORM(0x100000)", result_val, 32'h8010_0000);

    // Test 15: CADDQ(-100) = -100 + 3329 = 3229
    $display("\n--- CADDQ Test ---");
    cvxif_execute(build_instr(3'b001, 4'd4), 32'hFFFF_FF9C, 32'd0);
    check_result("CADDQ(-100)", result_val, 32'd3229);

    // ----- Summary -----
    $display("\n============================================================");
    $display(" Summary: %0d PASSED, %0d FAILED out of %0d tests",
             pass_count, fail_count, pass_count + fail_count);
    $display("============================================================");

    if (fail_count == 0)
      $display("ALL TESTS PASSED");
    else
      $display("SOME TESTS FAILED");

    #100;
    $finish;
  end

  // Timeout watchdog
  initial begin
    #500000;
    $display("[TIMEOUT] Simulation timed out!");
    $finish;
  end

endmodule
