// ============================================================================
// H_v1 Package - HORCRUX-faithful 4-algorithm ISE for CROC CVXIF
// Custom-3 opcode (0x7B / 7'b1111011)
// funct3 selects group, funct7[3:0] selects operation within group
//
// iverilog-compatible: uses localparam instead of typedef enum
// ============================================================================

`ifndef H_V1_PKG_SV
`define H_V1_PKG_SV

// -------------------------------------------------------------------------
// Group encoding via funct3
// -------------------------------------------------------------------------
`define GRP_KECCAK    3'b000
`define GRP_MOD_ARITH 3'b001
`define GRP_KARATSUBA 3'b010
`define GRP_GF_OPS    3'b011
`define GRP_CBD       3'b100
`define GRP_COMPRESS  3'b101
`define GRP_CONTROL   3'b110

// -------------------------------------------------------------------------
// 6-bit opcode encoding – 36 operations total
// -------------------------------------------------------------------------
// Keccak group
`define OP_SET_C        6'd0
`define OP_BCOP32_AB    6'd1
`define OP_SET_HI       6'd2
`define OP_ROL32_L      6'd3
`define OP_ROL32_H      6'd4
`define OP_XOR3         6'd5

// Modular arithmetic group
`define OP_BARRETT_K    6'd6
`define OP_BARRETT_D    6'd7
`define OP_MONT_K       6'd8
`define OP_MONT_D       6'd9
`define OP_CADDQ        6'd10

// Karatsuba group
`define OP_KARATS_1     6'd11
`define OP_KARATS_2     6'd12
`define OP_KARATS_3     6'd13
`define OP_KARATS_4     6'd14

// GF ops group
`define OP_GF_CLMUL_1   6'd15
`define OP_GF_CLMUL_2   6'd16
`define OP_GF_CLMUL_3   6'd17
`define OP_GF_CLMUL_4   6'd18

// CBD group
`define OP_CBD3_1       6'd19
`define OP_CBD3_2       6'd20
`define OP_CBD3_3       6'd21
`define OP_CBD3_4       6'd22
`define OP_CBD2_1       6'd23
`define OP_CBD2_2       6'd24
`define OP_CBD2_3       6'd25
`define OP_CBD2_4       6'd26
`define OP_CBD2_5       6'd27
`define OP_CBD2_6       6'd28
`define OP_CBD2_7       6'd29
`define OP_CBD2_8       6'd30

// Compress group
`define OP_COMPRESS_1   6'd31
`define OP_COMPRESS_2   6'd32
`define OP_COMPRESS_3   6'd33
`define OP_COMPRESS_4   6'd34
`define OP_REJ_UNIFORM  6'd35

// Invalid / NOP
`define OP_INVALID      6'd63

`endif
