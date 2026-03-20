// ============================================================================
// ISE Karatsuba — 4-step 32x32 GF(2) schoolbook multiply
// ============================================================================
`include "h_v1_pkg.sv"

module ise_karats (
  input  wire        clk_i,
  input  wire        rst_ni,
  input  wire        valid_i,
  input  wire [5:0]  op_i,
  input  wire [31:0] rs1_i,
  input  wire [31:0] rs2_i,
  output reg  [31:0] result_o
);

  // Internal state registers
  reg [62:0] p0_reg, p1_reg, pcross_reg;

  // -----------------------------------------------------------------------
  // 32x32 GF(2) schoolbook multiply (XOR of shifted copies)
  // -----------------------------------------------------------------------
  reg [62:0] product;
  integer i;

  always @(*) begin
    product = 63'd0;
    for (i = 0; i < 32; i = i + 1) begin
      if (rs1_i[i])
        product = product ^ ({31'd0, rs2_i} << i);
    end
  end

  // -----------------------------------------------------------------------
  // Cross term computation
  // -----------------------------------------------------------------------
  wire [62:0] cross_term_old;
  wire [62:0] cross_term_new;

  assign cross_term_old = pcross_reg ^ p0_reg ^ p1_reg;
  assign cross_term_new = product ^ p0_reg ^ p1_reg;

  // -----------------------------------------------------------------------
  // Output MUX
  // -----------------------------------------------------------------------
  always @(*) begin
    case (op_i)
      `OP_KARATS_1: result_o = product[31:0];
      `OP_KARATS_2: result_o = product[31:0];
      `OP_KARATS_3: result_o = {1'b0, cross_term_old[62:32]};
      `OP_KARATS_4: result_o = cross_term_new[31:0];
      default:      result_o = 32'd0;
    endcase
  end

  // -----------------------------------------------------------------------
  // Sequential: update registers
  // -----------------------------------------------------------------------
  always @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      p0_reg     <= 63'd0;
      p1_reg     <= 63'd0;
      pcross_reg <= 63'd0;
    end else if (valid_i) begin
      case (op_i)
        `OP_KARATS_1: p0_reg     <= product;
        `OP_KARATS_2: p1_reg     <= product;
        `OP_KARATS_3: pcross_reg <= product;
        default: ;
      endcase
    end
  end

endmodule
