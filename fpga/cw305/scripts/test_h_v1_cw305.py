#!/usr/bin/env python3
"""
H_v1 PQC Coprocessor — CW305 Functional Test
==============================================
Tests the H_v1 HORCRUX ISE coprocessor on the CW305-A35T board.

Two test modes:
  1. Built-in test sequence (10 hardcoded ML-KEM ISE tests in FPGA)
  2. Single-instruction mode (issue individual ISE ops from host)

Usage:
  python3 test_h_v1_cw305.py --bitstream ../out/h_v1_cw305.bit
  python3 test_h_v1_cw305.py --no-program   # Skip programming, board already loaded

USB Register Map:
  REG 0x00: instruction word (W)
  REG 0x01: rs1 value (W)
  REG 0x02: rs2 value (W)
  REG 0x03: control (W) — bit 0: issue single, bit 1: run test sequence
  REG 0x04: result (R)
  REG 0x05: status (R) — bit 0: result_valid, bit 1: test_complete, [15:8]: pass_count
  REG 0x06: magic = 0x48563031 ("HV01") (R)
  REG 0x07: identify = 0x43573035 ("CW05") (R)

Requirements:
  pip install chipwhisperer
  CW305 connected via USB, DIP S1=111 (programming mode)
"""

import chipwhisperer as cw
import time
import struct
import argparse
import sys

# =============================================================================
# Register addresses
# =============================================================================
REG_INSTR   = 0x00
REG_RS1     = 0x01
REG_RS2     = 0x02
REG_CTRL    = 0x03
REG_RESULT  = 0x04
REG_STATUS  = 0x05
REG_MAGIC   = 0x06
REG_IDENTIFY = 0x07

# Expected magic values
MAGIC_HV01  = 0x48563031   # "HV01"
MAGIC_CW05  = 0x43573035   # "CW05"

# =============================================================================
# Instruction encoding helpers
# =============================================================================
# Custom-3 opcode = 0x7B = 7'b1111011
# Format: {3'b000, funct7_lo[3:0], rs2[4:0], rs1[4:0], funct3[2:0], rd[4:0], 7'b1111011}

GRP_KECCAK    = 0b000
GRP_MOD_ARITH = 0b001
GRP_KARATSUBA = 0b010
GRP_GF_OPS    = 0b011
GRP_CBD       = 0b100
GRP_COMPRESS  = 0b101

def make_instr(funct3, funct7_lo):
    """Build a 32-bit custom-3 instruction word."""
    return ((funct7_lo & 0xF) << 25) | (funct3 << 12) | 0x7B


# =============================================================================
# Board interface class
# =============================================================================
class H_v1_CW305:
    def __init__(self, bitstream=None, program=True):
        print("Connecting to CW305...")
        self.scope = cw.scope()

        if program and bitstream:
            print(f"Programming: {bitstream}")
            self.target = cw.target(self.scope, cw.targets.CW305,
                                    bsfile=bitstream, force=True)
            self.target.pll.pll_outfreq_set(20e6, 1)
            time.sleep(0.5)
        else:
            print("Skipping programming (--no-program)")
            self.target = cw.target(self.scope, cw.targets.CW305)

        print("Connected.\n")

    def read_reg(self, addr):
        """Read a 32-bit register via USB."""
        raw = self.target.fpga_read(addr, 4)
        return int.from_bytes(raw, 'little')

    def write_reg(self, addr, value):
        """Write a 32-bit register via USB."""
        self.target.fpga_write(addr, value.to_bytes(4, 'little'))

    def verify_connection(self):
        """Check magic and identify registers."""
        magic = self.read_reg(REG_MAGIC)
        ident = self.read_reg(REG_IDENTIFY)

        magic_ok = (magic == MAGIC_HV01)
        ident_ok = (ident == MAGIC_CW05)

        print(f"  Magic:    0x{magic:08X}  {'OK' if magic_ok else 'FAIL (expected 0x48563031)'}")
        print(f"  Identify: 0x{ident:08X}  {'OK' if ident_ok else 'FAIL (expected 0x43573035)'}")

        return magic_ok and ident_ok

    def run_builtin_test(self):
        """Trigger the 10-test ML-KEM ISE sequence built into the FPGA."""
        # Pulse ctrl[1] to start test sequence
        self.write_reg(REG_CTRL, 0x00)
        time.sleep(0.01)
        self.write_reg(REG_CTRL, 0x02)   # bit 1 = run test
        time.sleep(0.01)
        self.write_reg(REG_CTRL, 0x00)   # deassert

        # Wait for completion (test_complete bit)
        for _ in range(100):
            status = self.read_reg(REG_STATUS)
            test_complete = (status >> 1) & 1
            if test_complete:
                break
            time.sleep(0.01)

        pass_count = (status >> 8) & 0xFF
        result_valid = status & 1

        return test_complete, pass_count

    def issue_single(self, funct3, funct7_lo, rs1, rs2):
        """Issue a single ISE instruction and read the result."""
        instr = make_instr(funct3, funct7_lo)

        # Write operands
        self.write_reg(REG_INSTR, instr)
        self.write_reg(REG_RS1, rs1 & 0xFFFFFFFF)
        self.write_reg(REG_RS2, rs2 & 0xFFFFFFFF)

        # Pulse ctrl[0] to issue
        self.write_reg(REG_CTRL, 0x00)
        time.sleep(0.005)
        self.write_reg(REG_CTRL, 0x01)   # bit 0 = issue
        time.sleep(0.005)
        self.write_reg(REG_CTRL, 0x00)

        # Wait for result
        for _ in range(50):
            status = self.read_reg(REG_STATUS)
            if status & 1:  # result_valid
                break
            time.sleep(0.005)

        result = self.read_reg(REG_RESULT)
        return result

    def disconnect(self):
        self.scope.dis()


# =============================================================================
# Test vectors for single-instruction mode
# =============================================================================
SINGLE_TESTS = [
    # (name, funct3, funct7, rs1, rs2, expected, algorithm)

    # ---- ML-KEM ----
    ("Barrett_K(5000)",        GRP_MOD_ARITH, 0, 5000, 0,
     1671, "ML-KEM"),

    ("Barrett_K(10000)",       GRP_MOD_ARITH, 0, 10000, 0,
     13, "ML-KEM"),

    ("Mont_K(65536)",          GRP_MOD_ARITH, 2, 65536, 0,
     1, "ML-KEM"),

    ("CADDQ(-100)",            GRP_MOD_ARITH, 4, 0xFFFFFF9C, 0,
     3229, "ML-KEM"),

    ("CADDQ(100)",             GRP_MOD_ARITH, 4, 100, 0,
     100, "ML-KEM"),

    ("CBD2_1(0x03)",           GRP_CBD, 4, 0x03, 0,
     2, "ML-KEM"),

    ("CBD2_1(0x0C)",           GRP_CBD, 4, 0x0C, 0,
     0xFFFFFFFE, "ML-KEM"),  # -2 sign-extended

    ("COMPRESS_1(1000)",       GRP_COMPRESS, 0, 1000, 0,
     5, "ML-KEM"),

    # ---- ML-DSA ----
    ("Barrett_D(1000000)",     GRP_MOD_ARITH, 1, 1000000, 0,
     1000000, "ML-DSA"),

    ("Mont_D(0,1) [R*R^-1]",  GRP_MOD_ARITH, 3, 0, 1,
     1, "ML-DSA"),

    # ---- HQC ----
    ("KARATS_1(3,5)",          GRP_KARATSUBA, 0, 3, 5,
     0x0F, "HQC"),

    ("GF_CLMUL_1(0x0B,0x03)", GRP_GF_OPS, 0, 0x0B, 0x03,
     0x05, "HQC"),

    # ---- SLH-DSA / Keccak ----
    ("REJ_UNIFORM(0x100000)",  GRP_COMPRESS, 4, 0x00100000, 0,
     0x80100000, "SLH-DSA"),
]

# Keccak tests (must run in order due to accumulator state)
KECCAK_TESTS = [
    # SET_C: no meaningful result, but sets acc_c for subsequent tests
    ("SET_C(0xDEADBEEF)",      GRP_KECCAK, 0, 0xDEADBEEF, 0,
     None, "Keccak"),  # no writeback, result ignored

    ("BCOP32_AB(chi)",         GRP_KECCAK, 1, 0x12345678, 0xAAAAAAAA,
     0x4631423D, "Keccak"),

    ("XOR3(0x11..,0x22..)",    GRP_KECCAK, 5, 0x11111111, 0x22222222,
     0xED9E8DDC, "Keccak"),

    # SET_HI: sets acc_hi for rotate tests
    ("SET_HI(0xCAFEBABE)",     GRP_KECCAK, 2, 0xCAFEBABE, 0,
     None, "Keccak"),  # no writeback

    ("ROL32_L(rot4)",          GRP_KECCAK, 3, 0x12345678, 4,
     0x2345678C, "Keccak"),

    ("ROL32_H(rot4)",          GRP_KECCAK, 4, 0x12345678, 4,
     0xAFEBABE1, "Keccak"),
]


# =============================================================================
# Main test runner
# =============================================================================
def run_tests(board):
    total = 0
    passed = 0
    failed_list = []

    print("=" * 70)
    print("  H_v1 PQC Coprocessor — CW305 Functional Test")
    print("=" * 70)

    # ---- Step 1: Connection check ----
    print("\n[1] Connection Verification")
    if not board.verify_connection():
        print("\n  FATAL: Connection failed. Check board and DIP switches.")
        return False

    # ---- Step 2: Built-in test sequence ----
    print("\n[2] Built-in ML-KEM Test Sequence (10 tests in FPGA FSM)")
    test_complete, pass_count = board.run_builtin_test()

    if test_complete:
        print(f"  Test complete: {pass_count}/10 passed")
        if pass_count == 10:
            print("  BUILT-IN TEST: ALL PASSED")
        else:
            print(f"  BUILT-IN TEST: {10 - pass_count} FAILED")
    else:
        print("  BUILT-IN TEST: TIMEOUT (test did not complete)")
        pass_count = 0

    # ---- Step 3: Single-instruction tests ----
    print("\n[3] Single-Instruction Tests (host-driven)")

    # Independent tests (no accumulator dependency)
    current_algo = ""
    for (name, f3, f7, rs1, rs2, expected, algo) in SINGLE_TESTS:
        if algo != current_algo:
            print(f"\n  --- {algo} ---")
            current_algo = algo

        total += 1
        result = board.issue_single(f3, f7, rs1, rs2)

        match = (result == expected)
        status = "PASS" if match else "FAIL"

        if match:
            passed += 1
            print(f"  [{status}] {name}: 0x{result:08X}")
        else:
            failed_list.append(name)
            print(f"  [{status}] {name}: got 0x{result:08X}, expected 0x{expected:08X}")

    # Keccak tests (must run in order)
    print(f"\n  --- Keccak (ordered) ---")
    for (name, f3, f7, rs1, rs2, expected, algo) in KECCAK_TESTS:
        total += 1
        result = board.issue_single(f3, f7, rs1, rs2)

        if expected is None:
            # No writeback op (SET_C, SET_HI) — just issue, don't check result
            passed += 1
            print(f"  [PASS] {name}: issued (no writeback)")
            continue

        match = (result == expected)
        status = "PASS" if match else "FAIL"

        if match:
            passed += 1
            print(f"  [{status}] {name}: 0x{result:08X}")
        else:
            failed_list.append(name)
            print(f"  [{status}] {name}: got 0x{result:08X}, expected 0x{expected:08X}")

    # ---- Summary ----
    print("\n" + "=" * 70)
    print(f"  BUILT-IN TEST:  {pass_count}/10")
    print(f"  SINGLE TESTS:   {passed}/{total}")
    print(f"  TOTAL:          {pass_count + passed}/{10 + total}")

    if failed_list:
        print(f"\n  Failed tests:")
        for name in failed_list:
            print(f"    - {name}")

    all_pass = (pass_count == 10) and (passed == total)

    if all_pass:
        print("\n  *** ALL TESTS PASSED ***")
    else:
        print(f"\n  *** {10 + total - pass_count - passed} TEST(S) FAILED ***")

    print("=" * 70)
    return all_pass


# =============================================================================
# Entry point
# =============================================================================
if __name__ == '__main__':
    parser = argparse.ArgumentParser(
        description='H_v1 PQC Coprocessor — CW305 Functional Test')
    parser.add_argument('--bitstream', type=str,
                        default='../out/h_v1_cw305.bit',
                        help='Path to bitstream file')
    parser.add_argument('--no-program', action='store_true',
                        help='Skip programming (board already loaded)')
    args = parser.parse_args()

    board = H_v1_CW305(
        bitstream=args.bitstream,
        program=not args.no_program
    )

    try:
        success = run_tests(board)
    except KeyboardInterrupt:
        print("\nInterrupted.")
        success = False
    except Exception as e:
        print(f"\nError: {e}")
        success = False
    finally:
        board.disconnect()

    sys.exit(0 if success else 1)
