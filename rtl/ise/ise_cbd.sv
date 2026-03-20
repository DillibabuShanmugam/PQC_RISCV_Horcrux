// ============================================================================
// ISE CBD (Centered Binomial Distribution) — 12 sub-operations
// CBD3: popcount(3 bits) - popcount(3 bits), range [-3, +3]
// CBD2: popcount(2 bits) - popcount(2 bits), range [-2, +2]
// All combinational.
// ============================================================================
`include "h_v1_pkg.sv"

module ise_cbd (
  input  wire        clk_i,
  input  wire        rst_ni,
  input  wire [5:0]  op_i,
  input  wire [31:0] rs1_i,
  output reg  [31:0] result_o
);

  // -----------------------------------------------------------------------
  // CBD3: 6 bits per sample, popcount(low3) - popcount(high3)
  // popcount of 3 bits -> 2-bit unsigned result [0..3]
  // difference -> 3-bit signed result [-3..+3]
  // -----------------------------------------------------------------------
  wire [1:0] pop3_1a, pop3_1b, pop3_2a, pop3_2b;
  wire [1:0] pop3_3a, pop3_3b, pop3_4a, pop3_4b;

  assign pop3_1a = {1'b0, rs1_i[0]}  + {1'b0, rs1_i[1]}  + {1'b0, rs1_i[2]};
  assign pop3_1b = {1'b0, rs1_i[3]}  + {1'b0, rs1_i[4]}  + {1'b0, rs1_i[5]};
  assign pop3_2a = {1'b0, rs1_i[6]}  + {1'b0, rs1_i[7]}  + {1'b0, rs1_i[8]};
  assign pop3_2b = {1'b0, rs1_i[9]}  + {1'b0, rs1_i[10]} + {1'b0, rs1_i[11]};
  assign pop3_3a = {1'b0, rs1_i[12]} + {1'b0, rs1_i[13]} + {1'b0, rs1_i[14]};
  assign pop3_3b = {1'b0, rs1_i[15]} + {1'b0, rs1_i[16]} + {1'b0, rs1_i[17]};
  assign pop3_4a = {1'b0, rs1_i[18]} + {1'b0, rs1_i[19]} + {1'b0, rs1_i[20]};
  assign pop3_4b = {1'b0, rs1_i[21]} + {1'b0, rs1_i[22]} + {1'b0, rs1_i[23]};

  // 3-bit signed differences for CBD3
  wire signed [2:0] cbd3_1, cbd3_2, cbd3_3, cbd3_4;
  assign cbd3_1 = {1'b0, pop3_1a} - {1'b0, pop3_1b};
  assign cbd3_2 = {1'b0, pop3_2a} - {1'b0, pop3_2b};
  assign cbd3_3 = {1'b0, pop3_3a} - {1'b0, pop3_3b};
  assign cbd3_4 = {1'b0, pop3_4a} - {1'b0, pop3_4b};

  // -----------------------------------------------------------------------
  // CBD2: 4 bits per sample, popcount(low2) - popcount(high2)
  // popcount of 2 bits -> 2-bit unsigned result [0..2]
  // difference -> 3-bit signed result [-2..+2]
  // -----------------------------------------------------------------------
  wire [1:0] pop2_1a, pop2_1b, pop2_2a, pop2_2b;
  wire [1:0] pop2_3a, pop2_3b, pop2_4a, pop2_4b;
  wire [1:0] pop2_5a, pop2_5b, pop2_6a, pop2_6b;
  wire [1:0] pop2_7a, pop2_7b, pop2_8a, pop2_8b;

  assign pop2_1a = {1'b0, rs1_i[0]}  + {1'b0, rs1_i[1]};
  assign pop2_1b = {1'b0, rs1_i[2]}  + {1'b0, rs1_i[3]};
  assign pop2_2a = {1'b0, rs1_i[4]}  + {1'b0, rs1_i[5]};
  assign pop2_2b = {1'b0, rs1_i[6]}  + {1'b0, rs1_i[7]};
  assign pop2_3a = {1'b0, rs1_i[8]}  + {1'b0, rs1_i[9]};
  assign pop2_3b = {1'b0, rs1_i[10]} + {1'b0, rs1_i[11]};
  assign pop2_4a = {1'b0, rs1_i[12]} + {1'b0, rs1_i[13]};
  assign pop2_4b = {1'b0, rs1_i[14]} + {1'b0, rs1_i[15]};
  assign pop2_5a = {1'b0, rs1_i[16]} + {1'b0, rs1_i[17]};
  assign pop2_5b = {1'b0, rs1_i[18]} + {1'b0, rs1_i[19]};
  assign pop2_6a = {1'b0, rs1_i[20]} + {1'b0, rs1_i[21]};
  assign pop2_6b = {1'b0, rs1_i[22]} + {1'b0, rs1_i[23]};
  assign pop2_7a = {1'b0, rs1_i[24]} + {1'b0, rs1_i[25]};
  assign pop2_7b = {1'b0, rs1_i[26]} + {1'b0, rs1_i[27]};
  assign pop2_8a = {1'b0, rs1_i[28]} + {1'b0, rs1_i[29]};
  assign pop2_8b = {1'b0, rs1_i[30]} + {1'b0, rs1_i[31]};

  // 3-bit signed differences for CBD2
  wire signed [2:0] cbd2_1, cbd2_2, cbd2_3, cbd2_4;
  wire signed [2:0] cbd2_5, cbd2_6, cbd2_7, cbd2_8;
  assign cbd2_1 = {1'b0, pop2_1a} - {1'b0, pop2_1b};
  assign cbd2_2 = {1'b0, pop2_2a} - {1'b0, pop2_2b};
  assign cbd2_3 = {1'b0, pop2_3a} - {1'b0, pop2_3b};
  assign cbd2_4 = {1'b0, pop2_4a} - {1'b0, pop2_4b};
  assign cbd2_5 = {1'b0, pop2_5a} - {1'b0, pop2_5b};
  assign cbd2_6 = {1'b0, pop2_6a} - {1'b0, pop2_6b};
  assign cbd2_7 = {1'b0, pop2_7a} - {1'b0, pop2_7b};
  assign cbd2_8 = {1'b0, pop2_8a} - {1'b0, pop2_8b};

  // -----------------------------------------------------------------------
  // Output MUX with sign extension
  // -----------------------------------------------------------------------
  always @(*) begin
    case (op_i)
      `OP_CBD3_1: result_o = {{29{cbd3_1[2]}}, cbd3_1};
      `OP_CBD3_2: result_o = {{29{cbd3_2[2]}}, cbd3_2};
      `OP_CBD3_3: result_o = {{29{cbd3_3[2]}}, cbd3_3};
      `OP_CBD3_4: result_o = {{29{cbd3_4[2]}}, cbd3_4};
      `OP_CBD2_1: result_o = {{29{cbd2_1[2]}}, cbd2_1};
      `OP_CBD2_2: result_o = {{29{cbd2_2[2]}}, cbd2_2};
      `OP_CBD2_3: result_o = {{29{cbd2_3[2]}}, cbd2_3};
      `OP_CBD2_4: result_o = {{29{cbd2_4[2]}}, cbd2_4};
      `OP_CBD2_5: result_o = {{29{cbd2_5[2]}}, cbd2_5};
      `OP_CBD2_6: result_o = {{29{cbd2_6[2]}}, cbd2_6};
      `OP_CBD2_7: result_o = {{29{cbd2_7[2]}}, cbd2_7};
      `OP_CBD2_8: result_o = {{29{cbd2_8[2]}}, cbd2_8};
      default:    result_o = 32'd0;
    endcase
  end

endmodule
