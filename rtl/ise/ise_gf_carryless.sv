// ============================================================================
// ISE GF(2) Carryless Multiply — 4-step 8x8 GF(2) multiply
// All combinational.
// ============================================================================
`include "h_v1_pkg.sv"

module ise_gf_carryless (
  input  wire        clk_i,
  input  wire        rst_ni,
  input  wire [5:0]  op_i,
  input  wire [31:0] rs1_i,
  input  wire [31:0] rs2_i,
  output wire [31:0] result_o
);

  // Lookup table entries
  wire [7:0] u0, u1, u2, u3;
  assign u0 = 8'd0;
  assign u1 = {1'b0, rs2_i[6:0]};
  assign u2 = {rs2_i[6:0], 1'b0};
  assign u3 = u2 ^ u1;

  // Select from lookup based on 2-bit index
  reg  [1:0] sel;
  reg  [7:0] u_sel;

  always @(*) begin
    case (op_i)
      `OP_GF_CLMUL_1: sel = rs1_i[1:0];
      `OP_GF_CLMUL_2: sel = rs1_i[3:2];
      `OP_GF_CLMUL_3: sel = rs1_i[5:4];
      `OP_GF_CLMUL_4: sel = rs1_i[7:6];
      default:         sel = 2'b00;
    endcase
  end

  always @(*) begin
    case (sel)
      2'b00: u_sel = u0;
      2'b01: u_sel = u1;
      2'b10: u_sel = u2;
      2'b11: u_sel = u3;
      default: u_sel = u0;
    endcase
  end

  // Shift amount based on step
  reg [3:0] shift;
  always @(*) begin
    case (op_i)
      `OP_GF_CLMUL_1: shift = 4'd0;
      `OP_GF_CLMUL_2: shift = 4'd2;
      `OP_GF_CLMUL_3: shift = 4'd4;
      `OP_GF_CLMUL_4: shift = 4'd6;
      default:         shift = 4'd0;
    endcase
  end

  // Result: shifted partial product, zero-extended to 32 bits
  wire [15:0] partial;
  assign partial  = ({8'd0, u_sel} << shift);
  assign result_o = {16'd0, partial};

endmodule
