// ============================================================================
// ISE Compress — 4 compress operations + REJ_UNIFORM
// All combinational.
// ============================================================================
`include "h_v1_pkg.sv"

module ise_compress (
  input  wire        clk_i,
  input  wire        rst_ni,
  input  wire [5:0]  op_i,
  input  wire [31:0] rs1_i,
  output reg  [31:0] result_o
);

  // -----------------------------------------------------------------------
  // Compress helper
  // u = rs1 + ((rs1 >> 15) & 3329)
  // y = (u << d) + 1664
  // p = y * 80635
  // result = (p >> 28) & mask
  // -----------------------------------------------------------------------
  wire [31:0] u_val;
  wire [31:0] rs1_adj;
  assign rs1_adj = (rs1_i >> 15) & 32'd3329;
  assign u_val   = rs1_i + rs1_adj;

  // Per-d computations
  wire [31:0] y4, y5, y10, y11;
  assign y4  = (u_val << 4)  + 32'd1664;
  assign y5  = (u_val << 5)  + 32'd1664;
  assign y10 = (u_val << 10) + 32'd1664;
  assign y11 = (u_val << 11) + 32'd1664;

  wire [63:0] p4, p5, p10, p11;
  assign p4  = y4  * 64'd80635;
  assign p5  = y5  * 64'd80635;
  assign p10 = y10 * 64'd80635;
  assign p11 = y11 * 64'd80635;

  wire [31:0] c1, c2, c3, c4;
  assign c1 = (p4[59:28])  & 32'h0000_000F;
  assign c2 = (p5[59:28])  & 32'h0000_001F;
  assign c3 = (p10[59:28]) & 32'h0000_03FF;
  assign c4 = (p11[59:28]) & 32'h0000_07FF;

  // -----------------------------------------------------------------------
  // REJ_UNIFORM: value = rs1[22:0], accept = (value < 8380417)
  // result = {accept, 8'b0, value[22:0]}
  // -----------------------------------------------------------------------
  wire [22:0] rej_val;
  wire        rej_accept;
  wire [31:0] rej_result;

  assign rej_val    = rs1_i[22:0];
  assign rej_accept = (rej_val < 23'd8380417) ? 1'b1 : 1'b0;
  assign rej_result = {rej_accept, 8'b0, rej_val};

  // -----------------------------------------------------------------------
  // Output MUX
  // -----------------------------------------------------------------------
  always @(*) begin
    case (op_i)
      `OP_COMPRESS_1:  result_o = c1;
      `OP_COMPRESS_2:  result_o = c2;
      `OP_COMPRESS_3:  result_o = c3;
      `OP_COMPRESS_4:  result_o = c4;
      `OP_REJ_UNIFORM: result_o = rej_result;
      default:         result_o = 32'd0;
    endcase
  end

endmodule
