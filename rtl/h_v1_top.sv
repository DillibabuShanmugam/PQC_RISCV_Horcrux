// ============================================================================
// H_v1 Coprocessor Top — HORCRUX-faithful 4-algorithm ISE for CROC CVXIF
// CVXIF FSM: IDLE -> ISE_RESULT -> RESULT_READY -> IDLE
// Hamming-3 encoded states
// ============================================================================
`include "h_v1_pkg.sv"

module h_v1_coprocessor_top (
  input  wire        clk_i,
  input  wire        rst_ni,

  // CVXIF Issue interface
  input  wire        x_issue_valid_i,
  output reg         x_issue_ready_o,
  input  wire [31:0] x_issue_req_instr_i,
  input  wire [31:0] x_issue_req_rs1_i,
  input  wire [31:0] x_issue_req_rs2_i,
  output reg         x_issue_resp_accept_o,

  // CVXIF Result interface
  output reg         x_result_valid_o,
  input  wire        x_result_ready_i,
  output reg  [31:0] x_result_data_o,

  // CVXIF Commit interface
  input  wire        x_commit_valid_i
);

  // -------------------------------------------------------------------------
  // FSM states – Hamming-3 encoded
  // -------------------------------------------------------------------------
  localparam [2:0] ST_IDLE         = 3'b000;
  localparam [2:0] ST_ISE_RESULT   = 3'b011;
  localparam [2:0] ST_RESULT_READY = 3'b101;

  reg [2:0] state_q, state_d;

  // -------------------------------------------------------------------------
  // Decode instruction: extract funct3 and funct7[3:0], map to 6-bit op
  // -------------------------------------------------------------------------
  wire [6:0]  instr_opcode;
  wire [2:0]  instr_funct3;
  wire [3:0]  instr_funct7_lo;

  assign instr_opcode    = x_issue_req_instr_i[6:0];
  assign instr_funct3    = x_issue_req_instr_i[14:12];
  assign instr_funct7_lo = x_issue_req_instr_i[28:25];

  reg [5:0] decoded_op;

  always @(*) begin
    decoded_op = `OP_INVALID;
    if (instr_opcode == 7'b1111011) begin
      case (instr_funct3)
        `GRP_KECCAK: begin
          case (instr_funct7_lo)
            4'd0: decoded_op = `OP_SET_C;
            4'd1: decoded_op = `OP_BCOP32_AB;
            4'd2: decoded_op = `OP_SET_HI;
            4'd3: decoded_op = `OP_ROL32_L;
            4'd4: decoded_op = `OP_ROL32_H;
            4'd5: decoded_op = `OP_XOR3;
            default: decoded_op = `OP_INVALID;
          endcase
        end
        `GRP_MOD_ARITH: begin
          case (instr_funct7_lo)
            4'd0: decoded_op = `OP_BARRETT_K;
            4'd1: decoded_op = `OP_BARRETT_D;
            4'd2: decoded_op = `OP_MONT_K;
            4'd3: decoded_op = `OP_MONT_D;
            4'd4: decoded_op = `OP_CADDQ;
            default: decoded_op = `OP_INVALID;
          endcase
        end
        `GRP_KARATSUBA: begin
          case (instr_funct7_lo)
            4'd0: decoded_op = `OP_KARATS_1;
            4'd1: decoded_op = `OP_KARATS_2;
            4'd2: decoded_op = `OP_KARATS_3;
            4'd3: decoded_op = `OP_KARATS_4;
            default: decoded_op = `OP_INVALID;
          endcase
        end
        `GRP_GF_OPS: begin
          case (instr_funct7_lo)
            4'd0: decoded_op = `OP_GF_CLMUL_1;
            4'd1: decoded_op = `OP_GF_CLMUL_2;
            4'd2: decoded_op = `OP_GF_CLMUL_3;
            4'd3: decoded_op = `OP_GF_CLMUL_4;
            default: decoded_op = `OP_INVALID;
          endcase
        end
        `GRP_CBD: begin
          case (instr_funct7_lo)
            4'd0:  decoded_op = `OP_CBD3_1;
            4'd1:  decoded_op = `OP_CBD3_2;
            4'd2:  decoded_op = `OP_CBD3_3;
            4'd3:  decoded_op = `OP_CBD3_4;
            4'd4:  decoded_op = `OP_CBD2_1;
            4'd5:  decoded_op = `OP_CBD2_2;
            4'd6:  decoded_op = `OP_CBD2_3;
            4'd7:  decoded_op = `OP_CBD2_4;
            4'd8:  decoded_op = `OP_CBD2_5;
            4'd9:  decoded_op = `OP_CBD2_6;
            4'd10: decoded_op = `OP_CBD2_7;
            4'd11: decoded_op = `OP_CBD2_8;
            default: decoded_op = `OP_INVALID;
          endcase
        end
        `GRP_COMPRESS: begin
          case (instr_funct7_lo)
            4'd0: decoded_op = `OP_COMPRESS_1;
            4'd1: decoded_op = `OP_COMPRESS_2;
            4'd2: decoded_op = `OP_COMPRESS_3;
            4'd3: decoded_op = `OP_COMPRESS_4;
            4'd4: decoded_op = `OP_REJ_UNIFORM;
            default: decoded_op = `OP_INVALID;
          endcase
        end
        default: decoded_op = `OP_INVALID;
      endcase
    end
  end

  // Registered operands and decoded op
  reg [31:0] rs1_reg, rs2_reg;
  reg [5:0]  op_reg;
  reg [31:0] result_reg;

  // -------------------------------------------------------------------------
  // ISE module outputs
  // -------------------------------------------------------------------------
  wire [31:0] keccak_result;
  wire [31:0] mod_result;
  wire [31:0] karats_result;
  wire [31:0] gf_result;
  wire [31:0] cbd_result;
  wire [31:0] compress_result;

  // -------------------------------------------------------------------------
  // ISE module instantiations
  // -------------------------------------------------------------------------
  ise_keccak_ops u_keccak (
    .clk_i    (clk_i),
    .rst_ni   (rst_ni),
    .valid_i  (state_q == ST_ISE_RESULT),
    .op_i     (op_reg),
    .rs1_i    (rs1_reg),
    .rs2_i    (rs2_reg),
    .result_o (keccak_result)
  );

  ise_mod_reduce u_mod (
    .clk_i    (clk_i),
    .rst_ni   (rst_ni),
    .op_i     (op_reg),
    .rs1_i    (rs1_reg),
    .rs2_i    (rs2_reg),
    .result_o (mod_result)
  );

  ise_karats u_karats (
    .clk_i    (clk_i),
    .rst_ni   (rst_ni),
    .valid_i  (state_q == ST_ISE_RESULT),
    .op_i     (op_reg),
    .rs1_i    (rs1_reg),
    .rs2_i    (rs2_reg),
    .result_o (karats_result)
  );

  ise_gf_carryless u_gf (
    .clk_i    (clk_i),
    .rst_ni   (rst_ni),
    .op_i     (op_reg),
    .rs1_i    (rs1_reg),
    .rs2_i    (rs2_reg),
    .result_o (gf_result)
  );

  ise_cbd u_cbd (
    .clk_i    (clk_i),
    .rst_ni   (rst_ni),
    .op_i     (op_reg),
    .rs1_i    (rs1_reg),
    .result_o (cbd_result)
  );

  ise_compress u_compress (
    .clk_i    (clk_i),
    .rst_ni   (rst_ni),
    .op_i     (op_reg),
    .rs1_i    (rs1_reg),
    .result_o (compress_result)
  );

  // -------------------------------------------------------------------------
  // Result MUX based on decoded op group
  // -------------------------------------------------------------------------
  reg [31:0] ise_result;

  always @(*) begin
    case (op_reg)
      `OP_SET_C, `OP_BCOP32_AB, `OP_SET_HI,
      `OP_ROL32_L, `OP_ROL32_H, `OP_XOR3:
        ise_result = keccak_result;

      `OP_BARRETT_K, `OP_BARRETT_D, `OP_MONT_K,
      `OP_MONT_D, `OP_CADDQ:
        ise_result = mod_result;

      `OP_KARATS_1, `OP_KARATS_2, `OP_KARATS_3, `OP_KARATS_4:
        ise_result = karats_result;

      `OP_GF_CLMUL_1, `OP_GF_CLMUL_2, `OP_GF_CLMUL_3, `OP_GF_CLMUL_4:
        ise_result = gf_result;

      `OP_CBD3_1, `OP_CBD3_2, `OP_CBD3_3, `OP_CBD3_4,
      `OP_CBD2_1, `OP_CBD2_2, `OP_CBD2_3, `OP_CBD2_4,
      `OP_CBD2_5, `OP_CBD2_6, `OP_CBD2_7, `OP_CBD2_8:
        ise_result = cbd_result;

      `OP_COMPRESS_1, `OP_COMPRESS_2, `OP_COMPRESS_3,
      `OP_COMPRESS_4, `OP_REJ_UNIFORM:
        ise_result = compress_result;

      default:
        ise_result = 32'd0;
    endcase
  end

  // -------------------------------------------------------------------------
  // FSM
  // -------------------------------------------------------------------------
  wire accept_issue;
  assign accept_issue = (decoded_op != `OP_INVALID);

  always @(*) begin
    state_d               = state_q;
    x_issue_ready_o       = 1'b0;
    x_issue_resp_accept_o = 1'b0;
    x_result_valid_o      = 1'b0;
    x_result_data_o       = 32'd0;

    case (state_q)
      ST_IDLE: begin
        x_issue_ready_o       = 1'b1;
        x_issue_resp_accept_o = accept_issue;
        if (x_issue_valid_i && accept_issue)
          state_d = ST_ISE_RESULT;
      end

      ST_ISE_RESULT: begin
        state_d = ST_RESULT_READY;
      end

      ST_RESULT_READY: begin
        x_result_valid_o = 1'b1;
        x_result_data_o  = result_reg;
        if (x_result_ready_i)
          state_d = ST_IDLE;
      end

      default: state_d = ST_IDLE;
    endcase
  end

  // -------------------------------------------------------------------------
  // Registered logic
  // -------------------------------------------------------------------------
  always @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      state_q    <= ST_IDLE;
      rs1_reg    <= 32'd0;
      rs2_reg    <= 32'd0;
      op_reg     <= `OP_INVALID;
      result_reg <= 32'd0;
    end else begin
      state_q <= state_d;

      // Capture operands on issue accept
      if (state_q == ST_IDLE && x_issue_valid_i && accept_issue) begin
        rs1_reg <= x_issue_req_rs1_i;
        rs2_reg <= x_issue_req_rs2_i;
        op_reg  <= decoded_op;
      end

      // Capture result in ISE_RESULT state
      if (state_q == ST_ISE_RESULT) begin
        result_reg <= ise_result;
      end
    end
  end

endmodule
