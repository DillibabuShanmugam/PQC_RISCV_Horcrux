// =============================================================================
// H_v1 PQC Coprocessor — CW305-A35T FPGA Top Wrapper
// =============================================================================
//
// Standalone wrapper (no full CROC SoC) for fault injection evaluation.
// Instantiates h_v1_coprocessor_top directly and drives CVXIF from USB
// register commands or a hardcoded ML-KEM test sequence FSM.
//
// USB Register Map:
//   REG 0x00: instruction word (W)
//   REG 0x01: rs1 value (W)
//   REG 0x02: rs2 value (W)
//   REG 0x03: control (W) — bit 0: issue instruction, bit 1: run test sequence
//   REG 0x04: result (R)
//   REG 0x05: status (R) — bit 0: result valid, bit 1: test complete, [15:8]: pass count
//   REG 0x06: magic = 0x48563031 ("HV01") (R)
//   REG 0x07: identify = 0x43573035 ("CW05") (R)
//
// DIP switch S2 mapping:
//   J16 — Clock source:  0 = PLL_CLK1 (normal),  1 = CW HS-IO (glitch clock)
//   K15 — Fetch enable:  0 = core halted,         1 = core runs
//
// Adapted from croc_cw305.sv (MX coprocessor project)
// =============================================================================

`default_nettype none
`timescale 1ns / 1ps

module h_v1_cw305_top #(
  parameter int unsigned pADDR_WIDTH   = 21,
  parameter int unsigned pBYTECNT_SIZE = 7
) (
  // ---- Clocks ----
  input  wire   pll_clk1,     // N13: CDCE906 PLL Ch1 (20 MHz)
  input  wire   tio_clkin,    // N14: CW Husky HS-IO clock (glitch clock)
  input  wire   usb_clk,      // F5:  SAM3U USB bus clock (96 MHz)

  // ---- Reset ----
  input  wire   rst_n,        // R1:  Push-button SW4 (active low)

  // ---- DIP switch S2 ----
  input  wire   j16_sel,      // J16: Clock source select
  input  wire   k16_sel,      // K16: HS-Out enable
  input  wire   k15_sel,      // K15: Fetch enable
  input  wire   l14_sel,      // L14: Spare

  // ---- LEDs ----
  output wire   led1,         // T2
  output wire   led2,         // T3
  output wire   led3,         // T4

  // ---- UART (20-pin connector) ----
  output wire   uart_tx_o,    // P16: IO1
  input  wire   uart_rx_i,    // R16: IO2

  // ---- Trigger (20-pin connector) ----
  output wire   trig_out,     // T14: IO4

  // ---- ADC sampling clock output ----
  output wire   ext_clock,    // M16

  // ---- JTAG (JP3 header) ----
  input  wire   jtag_tck_i,   // A13
  input  wire   jtag_tms_i,   // B15
  input  wire   jtag_tdi_i,   // B12
  output wire   jtag_tdo_o,   // C11
  input  wire   jtag_trst_ni, // C14

  // ---- Scan chain (JP3 header) ----
  input  wire   scan_en_i,       // A12
  input  wire   scan_capture_i,  // A14
  input  wire   scan_in_i,       // B14
  output wire   scan_out_o,      // C13

  // ---- SAM3U USB parallel bus ----
  inout  wire  [7:0] usb_data,
  input  wire  [pADDR_WIDTH-1:0] usb_addr,
  input  wire        usb_rdn,
  input  wire        usb_wrn,
  input  wire        usb_cen,
  input  wire        usb_alen
);

  // =========================================================================
  // USB clock buffer
  // =========================================================================
  wire usb_clk_buf;
  BUFG i_usb_clk_buf (.I(usb_clk), .O(usb_clk_buf));

  // =========================================================================
  // Clock mux: PLL_CLK1 (normal) vs CW HS-IO (glitch clock)
  // =========================================================================
  wire soc_clk;

  BUFGMUX_CTRL i_clk_mux (
    .O  ( soc_clk    ),
    .I0 ( pll_clk1   ),   // S=0: PLL (normal)
    .I1 ( tio_clkin  ),   // S=1: CW Husky (glitch)
    .S  ( j16_sel    )
  );

  // =========================================================================
  // ADC sampling clock output
  // =========================================================================
  assign ext_clock = k16_sel ? soc_clk : 1'b0;

  // =========================================================================
  // Reset synchronizer (2-FF)
  // =========================================================================
  reg rst_ff1, synced_rst_n;

  always @(posedge soc_clk or negedge rst_n) begin
    if (!rst_n) begin
      rst_ff1      <= 1'b0;
      synced_rst_n <= 1'b0;
    end else begin
      rst_ff1      <= 1'b1;
      synced_rst_n <= rst_ff1;
    end
  end

  // =========================================================================
  // Heartbeat LEDs
  // =========================================================================
  reg [24:0] usb_heartbeat;
  always @(posedge usb_clk_buf) usb_heartbeat <= usb_heartbeat + 25'd1;
  assign led1 = usb_heartbeat[24];

  reg [22:0] soc_heartbeat;
  always @(posedge soc_clk) soc_heartbeat <= soc_heartbeat + 23'd1;
  assign led2 = soc_heartbeat[22];

  // =========================================================================
  // SAM3U USB register bridge
  // =========================================================================
  wire [7:0] usb_dout;
  wire       usb_isout;
  wire [pADDR_WIDTH-1:pBYTECNT_SIZE] reg_address;
  wire [pBYTECNT_SIZE-1:0]           reg_bytecnt;
  wire [7:0] reg_datao;
  wire [7:0] reg_datai;
  wire       reg_read;
  wire       reg_write;
  wire       reg_addrvalid;

  cw305_usb_reg_fe #(
    .pADDR_WIDTH    (pADDR_WIDTH),
    .pBYTECNT_SIZE  (pBYTECNT_SIZE),
    .pREG_RDDLY_LEN (3)
  ) i_usb_reg_fe (
    .rst          (~rst_n),
    .usb_clk      (usb_clk_buf),
    .usb_din      (usb_data),
    .usb_dout     (usb_dout),
    .usb_rdn      (usb_rdn),
    .usb_wrn      (usb_wrn),
    .usb_cen      (usb_cen),
    .usb_alen     (usb_alen),
    .usb_addr     (usb_addr),
    .usb_isout    (usb_isout),
    .reg_address  (reg_address),
    .reg_bytecnt  (reg_bytecnt),
    .reg_datao    (reg_datao),
    .reg_datai    (reg_datai),
    .reg_read     (reg_read),
    .reg_write    (reg_write),
    .reg_addrvalid(reg_addrvalid)
  );

  assign usb_data = usb_isout ? usb_dout : 8'bZ;

  // =========================================================================
  // USB write registers (usb_clk domain)
  // =========================================================================
  reg [31:0] reg_instr;     // REG 0x00: instruction word
  reg [31:0] reg_rs1;       // REG 0x01: rs1 value
  reg [31:0] reg_rs2;       // REG 0x02: rs2 value
  reg [31:0] reg_ctrl;      // REG 0x03: control bits

  always @(posedge usb_clk_buf) begin
    if (~rst_n) begin
      reg_instr <= 32'd0;
      reg_rs1   <= 32'd0;
      reg_rs2   <= 32'd0;
      reg_ctrl  <= 32'd0;
    end else if (reg_write) begin
      case (reg_address)
        14'h00: begin
          case (reg_bytecnt[1:0])
            2'd0: reg_instr[7:0]   <= reg_datao;
            2'd1: reg_instr[15:8]  <= reg_datao;
            2'd2: reg_instr[23:16] <= reg_datao;
            2'd3: reg_instr[31:24] <= reg_datao;
          endcase
        end
        14'h01: begin
          case (reg_bytecnt[1:0])
            2'd0: reg_rs1[7:0]   <= reg_datao;
            2'd1: reg_rs1[15:8]  <= reg_datao;
            2'd2: reg_rs1[23:16] <= reg_datao;
            2'd3: reg_rs1[31:24] <= reg_datao;
          endcase
        end
        14'h02: begin
          case (reg_bytecnt[1:0])
            2'd0: reg_rs2[7:0]   <= reg_datao;
            2'd1: reg_rs2[15:8]  <= reg_datao;
            2'd2: reg_rs2[23:16] <= reg_datao;
            2'd3: reg_rs2[31:24] <= reg_datao;
          endcase
        end
        14'h03: begin
          case (reg_bytecnt[1:0])
            2'd0: reg_ctrl[7:0]   <= reg_datao;
            2'd1: reg_ctrl[15:8]  <= reg_datao;
            2'd2: reg_ctrl[23:16] <= reg_datao;
            2'd3: reg_ctrl[31:24] <= reg_datao;
          endcase
        end
        default: ;
      endcase
    end
  end

  // =========================================================================
  // CDC: USB registers -> soc_clk domain (2-FF synchronizers)
  // =========================================================================
  reg [31:0] instr_sync1, instr_sync2;
  reg [31:0] rs1_sync1,   rs1_sync2;
  reg [31:0] rs2_sync1,   rs2_sync2;
  reg [1:0]  ctrl_sync1,  ctrl_sync2;

  always @(posedge soc_clk or negedge synced_rst_n) begin
    if (!synced_rst_n) begin
      instr_sync1 <= 32'd0; instr_sync2 <= 32'd0;
      rs1_sync1   <= 32'd0; rs1_sync2   <= 32'd0;
      rs2_sync1   <= 32'd0; rs2_sync2   <= 32'd0;
      ctrl_sync1  <= 2'd0;  ctrl_sync2  <= 2'd0;
    end else begin
      instr_sync1 <= reg_instr;  instr_sync2 <= instr_sync1;
      rs1_sync1   <= reg_rs1;    rs1_sync2   <= rs1_sync1;
      rs2_sync1   <= reg_rs2;    rs2_sync2   <= rs2_sync1;
      ctrl_sync1  <= reg_ctrl[1:0]; ctrl_sync2 <= ctrl_sync1;
    end
  end

  // =========================================================================
  // H_v1 Coprocessor instance
  // =========================================================================
  reg         copro_issue_valid;
  wire        copro_issue_ready;
  reg  [31:0] copro_instr;
  reg  [31:0] copro_rs1;
  reg  [31:0] copro_rs2;
  wire        copro_accept;
  wire        copro_result_valid;
  reg         copro_result_ready;
  wire [31:0] copro_result_data;

  h_v1_coprocessor_top i_h_v1 (
    .clk_i                (soc_clk),
    .rst_ni               (synced_rst_n),
    .x_issue_valid_i      (copro_issue_valid),
    .x_issue_ready_o      (copro_issue_ready),
    .x_issue_req_instr_i  (copro_instr),
    .x_issue_req_rs1_i    (copro_rs1),
    .x_issue_req_rs2_i    (copro_rs2),
    .x_issue_resp_accept_o(copro_accept),
    .x_result_valid_o     (copro_result_valid),
    .x_result_ready_i     (copro_result_ready),
    .x_result_data_o      (copro_result_data),
    .x_commit_valid_i     (1'b0)
  );

  // =========================================================================
  // Instruction builder function (combinational)
  // {3'b000, funct7_lo[3:0], rs2[4:0], rs1[4:0], funct3[2:0], rd[4:0], 7'b1111011}
  // =========================================================================
  function [31:0] mk_instr;
    input [2:0] funct3;
    input [3:0] funct7_lo;
    begin
      mk_instr = {3'b000, funct7_lo, 5'd0, 5'd0, funct3, 5'd0, 7'b1111011};
    end
  endfunction

  // =========================================================================
  // ML-KEM Test Sequence FSM
  // 10 hardcoded ISE operations with expected results
  // =========================================================================
  localparam TEST_COUNT = 10;

  // Test ROM: {instruction[31:0], rs1[31:0], rs2[31:0], expected[31:0]}
  reg [31:0] test_instr   [0:TEST_COUNT-1];
  reg [31:0] test_rs1     [0:TEST_COUNT-1];
  reg [31:0] test_rs2     [0:TEST_COUNT-1];
  reg [31:0] test_expected [0:TEST_COUNT-1];

  initial begin
    // Test 0: Barrett_K(5000) = 1671
    test_instr[0]    = {3'b000, 4'd0, 5'd0, 5'd0, 3'b001, 5'd0, 7'b1111011};
    test_rs1[0]      = 32'd5000;
    test_rs2[0]      = 32'd0;
    test_expected[0]  = 32'd1671;

    // Test 1: Mont_K(65536, 0) = 1
    test_instr[1]    = {3'b000, 4'd2, 5'd0, 5'd0, 3'b001, 5'd0, 7'b1111011};
    test_rs1[1]      = 32'd65536;
    test_rs2[1]      = 32'd0;
    test_expected[1]  = 32'd1;

    // Test 2: CADDQ(-100) = 3229
    test_instr[2]    = {3'b000, 4'd4, 5'd0, 5'd0, 3'b001, 5'd0, 7'b1111011};
    test_rs1[2]      = 32'hFFFFFF9C;  // -100 in 2's complement
    test_rs2[2]      = 32'd0;
    test_expected[2]  = 32'd3229;

    // Test 3: CBD2_1(0x03) = 2
    test_instr[3]    = {3'b000, 4'd4, 5'd0, 5'd0, 3'b100, 5'd0, 7'b1111011};
    test_rs1[3]      = 32'h00000003;
    test_rs2[3]      = 32'd0;
    test_expected[3]  = 32'd2;

    // Test 4: SET_C(0xDEADBEEF) = 0xDEADBEEF
    test_instr[4]    = {3'b000, 4'd0, 5'd0, 5'd0, 3'b000, 5'd0, 7'b1111011};
    test_rs1[4]      = 32'hDEADBEEF;
    test_rs2[4]      = 32'd0;
    test_expected[4]  = 32'hDEADBEEF;

    // Test 5: BCOP32_AB(0x12345678, 0xAAAAAAAA) = 0x4631423D
    test_instr[5]    = {3'b000, 4'd1, 5'd0, 5'd0, 3'b000, 5'd0, 7'b1111011};
    test_rs1[5]      = 32'h12345678;
    test_rs2[5]      = 32'hAAAAAAAA;
    test_expected[5]  = 32'h4631423D;

    // Test 6: COMPRESS_1(1000) = 5
    test_instr[6]    = {3'b000, 4'd0, 5'd0, 5'd0, 3'b101, 5'd0, 7'b1111011};
    test_rs1[6]      = 32'd1000;
    test_rs2[6]      = 32'd0;
    test_expected[6]  = 32'd5;

    // Test 7: KARATS_1(3, 5) = 0x0F
    test_instr[7]    = {3'b000, 4'd0, 5'd0, 5'd0, 3'b010, 5'd0, 7'b1111011};
    test_rs1[7]      = 32'd3;
    test_rs2[7]      = 32'd5;
    test_expected[7]  = 32'h0000000F;

    // Test 8: GF_CLMUL_1(0x0B, 0x03) = 0x05
    test_instr[8]    = {3'b000, 4'd0, 5'd0, 5'd0, 3'b011, 5'd0, 7'b1111011};
    test_rs1[8]      = 32'h0000000B;
    test_rs2[8]      = 32'h00000003;
    test_expected[8]  = 32'h00000005;

    // Test 9: REJ_UNIFORM(0x100000) = 0x80100000
    test_instr[9]    = {3'b000, 4'd4, 5'd0, 5'd0, 3'b101, 5'd0, 7'b1111011};
    test_rs1[9]      = 32'h00100000;
    test_rs2[9]      = 32'd0;
    test_expected[9]  = 32'h80100000;
  end

  // Test sequence FSM states
  localparam [3:0] TS_IDLE        = 4'd0;
  localparam [3:0] TS_ISSUE       = 4'd1;
  localparam [3:0] TS_WAIT_ACCEPT = 4'd2;
  localparam [3:0] TS_WAIT_RESULT = 4'd3;
  localparam [3:0] TS_CHECK       = 4'd4;
  localparam [3:0] TS_NEXT        = 4'd5;
  localparam [3:0] TS_DONE        = 4'd6;
  localparam [3:0] TS_SINGLE_ISSUE = 4'd7;
  localparam [3:0] TS_SINGLE_WAIT  = 4'd8;
  localparam [3:0] TS_SINGLE_DONE  = 4'd9;

  reg [3:0]  ts_state;
  reg [3:0]  test_idx;
  reg [7:0]  pass_count;
  reg        test_complete;
  reg        result_valid_latch;
  reg [31:0] result_latch;
  reg        trigger_reg;

  // Edge detection for control bits (soc_clk domain)
  reg [1:0] ctrl_prev;
  wire ctrl_issue_pulse    = ctrl_sync2[0] & ~ctrl_prev[0];
  wire ctrl_test_pulse     = ctrl_sync2[1] & ~ctrl_prev[1];

  always @(posedge soc_clk or negedge synced_rst_n) begin
    if (!synced_rst_n) begin
      ts_state          <= TS_IDLE;
      test_idx          <= 4'd0;
      pass_count        <= 8'd0;
      test_complete     <= 1'b0;
      result_valid_latch <= 1'b0;
      result_latch      <= 32'd0;
      trigger_reg       <= 1'b0;
      copro_issue_valid <= 1'b0;
      copro_result_ready <= 1'b0;
      copro_instr       <= 32'd0;
      copro_rs1         <= 32'd0;
      copro_rs2         <= 32'd0;
      ctrl_prev         <= 2'd0;
    end else begin
      ctrl_prev <= ctrl_sync2;

      case (ts_state)
        TS_IDLE: begin
          copro_issue_valid  <= 1'b0;
          copro_result_ready <= 1'b0;
          trigger_reg        <= 1'b0;

          if (ctrl_test_pulse) begin
            // Start ML-KEM test sequence
            ts_state      <= TS_ISSUE;
            test_idx      <= 4'd0;
            pass_count    <= 8'd0;
            test_complete <= 1'b0;
            trigger_reg   <= 1'b1;
          end else if (ctrl_issue_pulse) begin
            // Single instruction issue from USB registers
            ts_state <= TS_SINGLE_ISSUE;
            result_valid_latch <= 1'b0;
          end
        end

        // ---- Single instruction mode ----
        TS_SINGLE_ISSUE: begin
          copro_instr       <= instr_sync2;
          copro_rs1         <= rs1_sync2;
          copro_rs2         <= rs2_sync2;
          copro_issue_valid <= 1'b1;
          if (copro_issue_ready && copro_accept) begin
            copro_issue_valid <= 1'b0;
            ts_state <= TS_SINGLE_WAIT;
          end
        end

        TS_SINGLE_WAIT: begin
          copro_issue_valid <= 1'b0;
          if (copro_result_valid) begin
            result_latch       <= copro_result_data;
            result_valid_latch <= 1'b1;
            copro_result_ready <= 1'b1;
            ts_state           <= TS_SINGLE_DONE;
          end
        end

        TS_SINGLE_DONE: begin
          copro_result_ready <= 1'b0;
          ts_state <= TS_IDLE;
        end

        // ---- Test sequence mode ----
        TS_ISSUE: begin
          copro_instr       <= test_instr[test_idx];
          copro_rs1         <= test_rs1[test_idx];
          copro_rs2         <= test_rs2[test_idx];
          copro_issue_valid <= 1'b1;
          ts_state          <= TS_WAIT_ACCEPT;
        end

        TS_WAIT_ACCEPT: begin
          if (copro_issue_ready && copro_accept) begin
            copro_issue_valid <= 1'b0;
            ts_state <= TS_WAIT_RESULT;
          end
        end

        TS_WAIT_RESULT: begin
          copro_issue_valid <= 1'b0;
          if (copro_result_valid) begin
            result_latch       <= copro_result_data;
            copro_result_ready <= 1'b1;
            ts_state           <= TS_CHECK;
          end
        end

        TS_CHECK: begin
          copro_result_ready <= 1'b0;
          if (result_latch == test_expected[test_idx])
            pass_count <= pass_count + 8'd1;
          ts_state <= TS_NEXT;
        end

        TS_NEXT: begin
          if (test_idx == TEST_COUNT - 1) begin
            ts_state      <= TS_DONE;
            test_complete <= 1'b1;
            trigger_reg   <= 1'b0;
          end else begin
            test_idx <= test_idx + 4'd1;
            ts_state <= TS_ISSUE;
          end
        end

        TS_DONE: begin
          trigger_reg <= 1'b0;
          // Stay in done until next test pulse resets via TS_IDLE
          if (ctrl_test_pulse) begin
            ts_state      <= TS_ISSUE;
            test_idx      <= 4'd0;
            pass_count    <= 8'd0;
            test_complete <= 1'b0;
            trigger_reg   <= 1'b1;
          end
        end

        default: ts_state <= TS_IDLE;
      endcase
    end
  end

  // Trigger output
  assign trig_out = trigger_reg;

  // LED3: test pass indicator
  assign led3 = (pass_count == TEST_COUNT) & test_complete;

  // =========================================================================
  // CDC: results from soc_clk -> usb_clk domain
  // =========================================================================
  reg [31:0] result_usb_sync1, result_usb_sync2;
  reg [7:0]  pass_usb_sync1,   pass_usb_sync2;
  reg        done_usb_sync1,   done_usb_sync2;
  reg        rvalid_usb_sync1, rvalid_usb_sync2;

  always @(posedge usb_clk_buf) begin
    result_usb_sync1 <= result_latch;       result_usb_sync2 <= result_usb_sync1;
    pass_usb_sync1   <= pass_count;         pass_usb_sync2   <= pass_usb_sync1;
    done_usb_sync1   <= test_complete;      done_usb_sync2   <= done_usb_sync1;
    rvalid_usb_sync1 <= result_valid_latch; rvalid_usb_sync2 <= rvalid_usb_sync1;
  end

  // =========================================================================
  // Register read mux (usb_clk domain)
  // =========================================================================
  reg [7:0] read_data;

  always @(*) begin
    read_data = 8'h00;
    case (reg_address)
      14'h04: // REG 0x04: result
        case (reg_bytecnt[1:0])
          2'd0: read_data = result_usb_sync2[7:0];
          2'd1: read_data = result_usb_sync2[15:8];
          2'd2: read_data = result_usb_sync2[23:16];
          2'd3: read_data = result_usb_sync2[31:24];
        endcase
      14'h05: // REG 0x05: status
        case (reg_bytecnt[1:0])
          2'd0: read_data = {6'b0, done_usb_sync2, rvalid_usb_sync2};
          2'd1: read_data = pass_usb_sync2;
          2'd2: read_data = 8'h00;
          2'd3: read_data = 8'h00;
        endcase
      14'h06: // REG 0x06: magic "HV01" = 0x48563031
        case (reg_bytecnt[1:0])
          2'd0: read_data = 8'h31; // '1'
          2'd1: read_data = 8'h30; // '0'
          2'd2: read_data = 8'h56; // 'V'
          2'd3: read_data = 8'h48; // 'H'
        endcase
      14'h07: // REG 0x07: identify "CW05" = 0x43573035
        case (reg_bytecnt[1:0])
          2'd0: read_data = 8'h35; // '5'
          2'd1: read_data = 8'h30; // '0'
          2'd2: read_data = 8'h57; // 'W'
          2'd3: read_data = 8'h43; // 'C'
        endcase
      default: read_data = 8'h00;
    endcase
  end

  reg [7:0] read_data_r;
  always @(posedge usb_clk_buf)
    read_data_r <= read_data;

  assign reg_datai = read_data_r;

  // =========================================================================
  // Unused outputs — tie off safely
  // =========================================================================
  assign uart_tx_o  = 1'b1;     // UART idle high
  assign jtag_tdo_o = 1'b0;
  assign scan_out_o = 1'b0;

endmodule

`default_nettype wire
