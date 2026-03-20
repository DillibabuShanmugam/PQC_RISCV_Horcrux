// ============================================================================
// ISE Modular Reduction — Barrett & Montgomery for ML-KEM (Q=3329) and
// ML-DSA (Q=8380417), plus CADDQ. All combinational, no FFs.
// ============================================================================
`include "h_v1_pkg.sv"

module ise_mod_reduce (
  input  wire        clk_i,
  input  wire        rst_ni,
  input  wire [5:0]  op_i,
  input  wire [31:0] rs1_i,
  input  wire [31:0] rs2_i,
  output reg  [31:0] result_o
);

  // -----------------------------------------------------------------------
  // Barrett reduction for ML-KEM  (a mod 3329)
  // t = (a * 5039) >> 24, result = a - t*3329, conditional subtract
  // -----------------------------------------------------------------------
  wire [47:0] bk_prod;
  wire [31:0] bk_t;
  wire [31:0] bk_r;
  wire [31:0] barrett_k_result;

  assign bk_prod = rs1_i * 32'd5039;
  assign bk_t    = bk_prod[47:24];
  assign bk_r    = rs1_i - bk_t * 32'd3329;
  assign barrett_k_result = (bk_r >= 32'd3329) ? (bk_r - 32'd3329) : bk_r;

  // -----------------------------------------------------------------------
  // Barrett reduction for ML-DSA (a mod 8380417)
  // t = (a * 262400) >> 41, r = a - t * Q, conditional subtract
  // 262400 = floor(2^41 / 8380417)
  // -----------------------------------------------------------------------
  wire [63:0] bd_prod;
  wire [31:0] bd_t;
  wire [31:0] bd_r;
  wire [31:0] barrett_d_result;

  assign bd_prod = rs1_i * 64'd262400;
  assign bd_t    = bd_prod[63:41];
  assign bd_r    = rs1_i - bd_t * 32'd8380417;
  assign barrett_d_result = (bd_r >= 32'd8380417) ? (bd_r - 32'd8380417) : bd_r;

  // -----------------------------------------------------------------------
  // Montgomery reduction for ML-KEM
  // -----------------------------------------------------------------------
  wire [15:0] mk_a16;
  wire [31:0] mk_m_lo;
  wire [31:0] mk_mq;
  wire signed [31:0] mk_diff;
  wire [31:0] mont_k_result;

  assign mk_a16  = rs1_i[15:0];
  assign mk_m_lo = mk_a16 * 16'd62209;
  assign mk_mq   = mk_m_lo[15:0] * 32'd3329;
  assign mk_diff = $signed(rs1_i) - $signed(mk_mq);
  assign mont_k_result = {{16{mk_diff[31]}}, mk_diff[31:16]};

  // -----------------------------------------------------------------------
  // Montgomery reduction for ML-DSA (64-bit input)
  // -----------------------------------------------------------------------
  wire [63:0] md_a64;
  wire [31:0] md_m32;
  wire [63:0] md_mq64;
  wire signed [63:0] md_diff;
  wire [31:0] mont_d_result;

  assign md_a64  = {rs2_i, rs1_i};
  assign md_m32  = md_a64[31:0] * 32'd4236238847;
  assign md_mq64 = md_m32 * 64'd8380417;
  assign md_diff = $signed(md_a64) - $signed(md_mq64);
  assign mont_d_result = md_diff[63:32];

  // -----------------------------------------------------------------------
  // CADDQ: if rs1 < 0 (signed) then rs1 + 3329 else rs1
  // -----------------------------------------------------------------------
  wire [31:0] caddq_result;
  assign caddq_result = ($signed(rs1_i) < 0) ? (rs1_i + 32'd3329) : rs1_i;

  // -----------------------------------------------------------------------
  // Output MUX
  // -----------------------------------------------------------------------
  always @(*) begin
    case (op_i)
      `OP_BARRETT_K: result_o = barrett_k_result;
      `OP_BARRETT_D: result_o = barrett_d_result;
      `OP_MONT_K:    result_o = mont_k_result;
      `OP_MONT_D:    result_o = mont_d_result;
      `OP_CADDQ:     result_o = caddq_result;
      default:       result_o = 32'd0;
    endcase
  end

endmodule
