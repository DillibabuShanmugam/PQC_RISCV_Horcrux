// ============================================================================
// ML-KEM ISE Instruction Macros for H_v1 HORCRUX Coprocessor
// Custom-3 opcode 0x7B (7'b1111011)
//
// Encoding: {3'b000, funct7_lo[3:0], rs2[4:0], rs1[4:0], funct3[2:0], rd[4:0], 7'b1111011}
// .insn r opcode, funct3, funct7, rd, rs1, rs2
//
// funct7 mapping: bits [31:25] of instruction = {3'b000, funct7_lo[3:0]}
//   funct7_lo=0 -> funct7=0x00, funct7_lo=1 -> funct7=0x02,
//   funct7_lo=2 -> funct7=0x04, funct7_lo=3 -> funct7=0x06, etc.
//   General: funct7 = funct7_lo << 1
// ============================================================================

#ifndef MLKEM_ISE_H
#define MLKEM_ISE_H

#include <stdint.h>

// ============================================================================
// Keccak group (funct3=0)
// ============================================================================

// SET_C: acc_c = rs1; rd = rs1
// funct7_lo=0 -> funct7=0x00
#define ISE_SET_C(rs1) \
    asm volatile(".insn r 0x7b, 0, 0, x0, %0, x0" :: "r"((uint32_t)(rs1)))

// BCOP32_AB: rd = rs1 ^ (~rs2 & acc_c)  (Keccak chi step)
// funct7_lo=1 -> funct7=0x02
#define ISE_BCOP32_AB(rd, rs1, rs2) \
    asm volatile(".insn r 0x7b, 0, 2, %0, %1, %2" : "=r"(rd) : "r"((uint32_t)(rs1)), "r"((uint32_t)(rs2)))

// SET_HI: acc_hi = rs1; rd = rs1
// funct7_lo=2 -> funct7=0x04
#define ISE_SET_HI(rs1) \
    asm volatile(".insn r 0x7b, 0, 4, x0, %0, x0" :: "r"((uint32_t)(rs1)))

// ROL32_L: rd = rotate_left(rs1, rs2[4:0])  (low half of 64-bit rotate)
// funct7_lo=3 -> funct7=0x06
#define ISE_ROL32_L(rd, rs1, rs2) \
    asm volatile(".insn r 0x7b, 0, 6, %0, %1, %2" : "=r"(rd) : "r"((uint32_t)(rs1)), "r"((uint32_t)(rs2)))

// ROL32_H: rd = rotate_left(rs1, rs2[4:0])  (high half of 64-bit rotate)
// funct7_lo=4 -> funct7=0x08
#define ISE_ROL32_H(rd, rs1, rs2) \
    asm volatile(".insn r 0x7b, 0, 8, %0, %1, %2" : "=r"(rd) : "r"((uint32_t)(rs1)), "r"((uint32_t)(rs2)))

// XOR3: rd = rs1 ^ rs2 ^ acc_c  (Keccak theta step)
// funct7_lo=5 -> funct7=0x0A
#define ISE_XOR3(rd, rs1, rs2) \
    asm volatile(".insn r 0x7b, 0, 10, %0, %1, %2" : "=r"(rd) : "r"((uint32_t)(rs1)), "r"((uint32_t)(rs2)))

// ============================================================================
// Modular arithmetic group (funct3=1)
// ============================================================================

// BARRETT_K: rd = rs1 mod 3329 (ML-KEM Barrett reduction)
// funct7_lo=0 -> funct7=0x00
#define ISE_BARRETT_K(rd, rs1) \
    asm volatile(".insn r 0x7b, 1, 0, %0, %1, x0" : "=r"(rd) : "r"((int32_t)(rs1)))

// BARRETT_D: rd = rs1 mod 8380417 (ML-DSA Barrett reduction)
// funct7_lo=1 -> funct7=0x02
#define ISE_BARRETT_D(rd, rs1) \
    asm volatile(".insn r 0x7b, 1, 2, %0, %1, x0" : "=r"(rd) : "r"((int32_t)(rs1)))

// MONT_K: rd = (rs1 * rs2 * R^-1) mod 3329 (ML-KEM Montgomery multiply)
// funct7_lo=2 -> funct7=0x04
#define ISE_MONT_K(rd, rs1, rs2) \
    asm volatile(".insn r 0x7b, 1, 4, %0, %1, %2" : "=r"(rd) : "r"((int32_t)(rs1)), "r"((int32_t)(rs2)))

// MONT_D: rd = (rs1 * rs2 * R^-1) mod 8380417 (ML-DSA Montgomery multiply)
// funct7_lo=3 -> funct7=0x06
#define ISE_MONT_D(rd, rs1, rs2) \
    asm volatile(".insn r 0x7b, 1, 6, %0, %1, %2" : "=r"(rd) : "r"((int32_t)(rs1)), "r"((int32_t)(rs2)))

// CADDQ: rd = (rs1 < 0) ? rs1 + 3329 : rs1 (conditional add Q for ML-KEM)
// funct7_lo=4 -> funct7=0x08
#define ISE_CADDQ(rd, rs1) \
    asm volatile(".insn r 0x7b, 1, 8, %0, %1, x0" : "=r"(rd) : "r"((int32_t)(rs1)))

// ============================================================================
// Karatsuba group (funct3=2)
// ============================================================================

// KARATS_1: rd = clmul_lo(rs1, rs2)  (Karatsuba step 1)
// funct7_lo=0 -> funct7=0x00
#define ISE_KARATS_1(rd, rs1, rs2) \
    asm volatile(".insn r 0x7b, 2, 0, %0, %1, %2" : "=r"(rd) : "r"((uint32_t)(rs1)), "r"((uint32_t)(rs2)))

// KARATS_2: rd = clmul_hi(rs1, rs2)  (Karatsuba step 2)
// funct7_lo=1 -> funct7=0x02
#define ISE_KARATS_2(rd, rs1, rs2) \
    asm volatile(".insn r 0x7b, 2, 2, %0, %1, %2" : "=r"(rd) : "r"((uint32_t)(rs1)), "r"((uint32_t)(rs2)))

// KARATS_3: rd = karatsuba_mid_lo(rs1, rs2)  (Karatsuba step 3)
// funct7_lo=2 -> funct7=0x04
#define ISE_KARATS_3(rd, rs1, rs2) \
    asm volatile(".insn r 0x7b, 2, 4, %0, %1, %2" : "=r"(rd) : "r"((uint32_t)(rs1)), "r"((uint32_t)(rs2)))

// KARATS_4: rd = karatsuba_mid_hi(rs1, rs2)  (Karatsuba step 4)
// funct7_lo=3 -> funct7=0x06
#define ISE_KARATS_4(rd, rs1, rs2) \
    asm volatile(".insn r 0x7b, 2, 6, %0, %1, %2" : "=r"(rd) : "r"((uint32_t)(rs1)), "r"((uint32_t)(rs2)))

// ============================================================================
// GF carryless multiply group (funct3=3)
// ============================================================================

// GF_CLMUL_1: rd = gf_clmul_lo(rs1, rs2)
// funct7_lo=0 -> funct7=0x00
#define ISE_GF_CLMUL_1(rd, rs1, rs2) \
    asm volatile(".insn r 0x7b, 3, 0, %0, %1, %2" : "=r"(rd) : "r"((uint32_t)(rs1)), "r"((uint32_t)(rs2)))

// GF_CLMUL_2: rd = gf_clmul_hi(rs1, rs2)
// funct7_lo=1 -> funct7=0x02
#define ISE_GF_CLMUL_2(rd, rs1, rs2) \
    asm volatile(".insn r 0x7b, 3, 2, %0, %1, %2" : "=r"(rd) : "r"((uint32_t)(rs1)), "r"((uint32_t)(rs2)))

// GF_CLMUL_3: rd = gf_clmul_mid_lo(rs1, rs2)
// funct7_lo=2 -> funct7=0x04
#define ISE_GF_CLMUL_3(rd, rs1, rs2) \
    asm volatile(".insn r 0x7b, 3, 4, %0, %1, %2" : "=r"(rd) : "r"((uint32_t)(rs1)), "r"((uint32_t)(rs2)))

// GF_CLMUL_4: rd = gf_clmul_mid_hi(rs1, rs2)
// funct7_lo=3 -> funct7=0x06
#define ISE_GF_CLMUL_4(rd, rs1, rs2) \
    asm volatile(".insn r 0x7b, 3, 6, %0, %1, %2" : "=r"(rd) : "r"((uint32_t)(rs1)), "r"((uint32_t)(rs2)))

// ============================================================================
// CBD group (funct3=4)
// ============================================================================

// CBD3_1..4: Centered Binomial Distribution eta=3 (ML-DSA noise sampling)
// funct7_lo=0..3 -> funct7=0x00,0x02,0x04,0x06
#define ISE_CBD3_1(rd, rs1) \
    asm volatile(".insn r 0x7b, 4, 0, %0, %1, x0" : "=r"(rd) : "r"((uint32_t)(rs1)))
#define ISE_CBD3_2(rd, rs1) \
    asm volatile(".insn r 0x7b, 4, 2, %0, %1, x0" : "=r"(rd) : "r"((uint32_t)(rs1)))
#define ISE_CBD3_3(rd, rs1) \
    asm volatile(".insn r 0x7b, 4, 4, %0, %1, x0" : "=r"(rd) : "r"((uint32_t)(rs1)))
#define ISE_CBD3_4(rd, rs1) \
    asm volatile(".insn r 0x7b, 4, 6, %0, %1, x0" : "=r"(rd) : "r"((uint32_t)(rs1)))

// CBD2_1..8: Centered Binomial Distribution eta=2 (ML-KEM noise sampling)
// funct7_lo=4..11 -> funct7=0x08,0x0A,0x0C,0x0E,0x10,0x12,0x14,0x16
#define ISE_CBD2_1(rd, rs1) \
    asm volatile(".insn r 0x7b, 4, 8, %0, %1, x0" : "=r"(rd) : "r"((uint32_t)(rs1)))
#define ISE_CBD2_2(rd, rs1) \
    asm volatile(".insn r 0x7b, 4, 10, %0, %1, x0" : "=r"(rd) : "r"((uint32_t)(rs1)))
#define ISE_CBD2_3(rd, rs1) \
    asm volatile(".insn r 0x7b, 4, 12, %0, %1, x0" : "=r"(rd) : "r"((uint32_t)(rs1)))
#define ISE_CBD2_4(rd, rs1) \
    asm volatile(".insn r 0x7b, 4, 14, %0, %1, x0" : "=r"(rd) : "r"((uint32_t)(rs1)))
#define ISE_CBD2_5(rd, rs1) \
    asm volatile(".insn r 0x7b, 4, 16, %0, %1, x0" : "=r"(rd) : "r"((uint32_t)(rs1)))
#define ISE_CBD2_6(rd, rs1) \
    asm volatile(".insn r 0x7b, 4, 18, %0, %1, x0" : "=r"(rd) : "r"((uint32_t)(rs1)))
#define ISE_CBD2_7(rd, rs1) \
    asm volatile(".insn r 0x7b, 4, 20, %0, %1, x0" : "=r"(rd) : "r"((uint32_t)(rs1)))
#define ISE_CBD2_8(rd, rs1) \
    asm volatile(".insn r 0x7b, 4, 22, %0, %1, x0" : "=r"(rd) : "r"((uint32_t)(rs1)))

// ============================================================================
// Compress group (funct3=5)
// ============================================================================

// COMPRESS_1: compress(x, d=4)  — ML-KEM ciphertext encoding d=4
// funct7_lo=0 -> funct7=0x00
#define ISE_COMPRESS_1(rd, rs1) \
    asm volatile(".insn r 0x7b, 5, 0, %0, %1, x0" : "=r"(rd) : "r"((int32_t)(rs1)))

// COMPRESS_2: compress(x, d=5)
// funct7_lo=1 -> funct7=0x02
#define ISE_COMPRESS_2(rd, rs1) \
    asm volatile(".insn r 0x7b, 5, 2, %0, %1, x0" : "=r"(rd) : "r"((int32_t)(rs1)))

// COMPRESS_3: compress(x, d=10)
// funct7_lo=2 -> funct7=0x04
#define ISE_COMPRESS_3(rd, rs1) \
    asm volatile(".insn r 0x7b, 5, 4, %0, %1, x0" : "=r"(rd) : "r"((int32_t)(rs1)))

// COMPRESS_4: compress(x, d=11)
// funct7_lo=3 -> funct7=0x06
#define ISE_COMPRESS_4(rd, rs1) \
    asm volatile(".insn r 0x7b, 5, 6, %0, %1, x0" : "=r"(rd) : "r"((int32_t)(rs1)))

// REJ_UNIFORM: rejection sampling for uniform distribution
// funct7_lo=4 -> funct7=0x08
#define ISE_REJ_UNIFORM(rd, rs1) \
    asm volatile(".insn r 0x7b, 5, 8, %0, %1, x0" : "=r"(rd) : "r"((uint32_t)(rs1)))

#endif // MLKEM_ISE_H
