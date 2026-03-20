#!/usr/bin/env python3
"""
CW305 Board Probe — Read ALL registers raw, no assumptions.
Just dumps what the board returns so you can verify before running tests.

Usage:
  python3 probe_board.py                              # Program + probe
  python3 probe_board.py --bitstream ../out/h_v1_cw305.bit
  python3 probe_board.py --no-program                 # Probe without programming
"""

import chipwhisperer as cw
import time
import sys
import argparse

def probe(bitstream=None, program=True):
    print("=" * 60)
    print("  CW305 Board Probe — Raw Register Dump")
    print("=" * 60)

    # ---- Connect ----
    print("\n[1] Connecting to CW305...")
    try:
        scope = cw.scope()
        print("    Scope: OK")
    except Exception as e:
        print(f"    Scope FAILED: {e}")
        return

    try:
        if program and bitstream:
            print(f"    Programming: {bitstream}")
            target = cw.target(scope, cw.targets.CW305,
                               bsfile=bitstream, force=True)
            target.pll.pll_outfreq_set(20e6, 1)
            time.sleep(0.5)
            print("    Programming: OK")
        else:
            target = cw.target(scope, cw.targets.CW305)
            print("    Connected (no programming)")
    except Exception as e:
        print(f"    Target FAILED: {e}")
        scope.dis()
        return

    # ---- Read all registers ----
    print("\n[2] Reading registers 0x00 — 0x0F (raw bytes):\n")
    print("    Addr | Raw Bytes          | Little-Endian 32b | ASCII      ")
    print("    -----+--------------------+-------------------+------------")

    for addr in range(16):
        try:
            raw = target.fpga_read(addr, 4)
            raw_bytes = list(raw)
            val = int.from_bytes(raw, 'little')
            # ASCII (printable only)
            ascii_str = ""
            for b in reversed(raw_bytes):
                ascii_str += chr(b) if 32 <= b < 127 else '.'
            print(f"    0x{addr:02X} | {raw_bytes[0]:02X} {raw_bytes[1]:02X} {raw_bytes[2]:02X} {raw_bytes[3]:02X}             | 0x{val:08X}        | {ascii_str}")
        except Exception as e:
            print(f"    0x{addr:02X} | ERROR: {e}")

    # ---- Try common magic locations from MX project too ----
    print("\n[3] Known magic register checks:")
    checks = [
        (0x02, 0x43524F43, "CROC (MX project magic at 0x02)"),
        (0x04, 0x43573035, "CW05 (MX project identify at 0x04)"),
        (0x06, 0x48563031, "HV01 (H_v1 magic at 0x06)"),
        (0x07, 0x43573035, "CW05 (H_v1 identify at 0x07)"),
    ]
    for addr, expected, label in checks:
        try:
            raw = target.fpga_read(addr, 4)
            val = int.from_bytes(raw, 'little')
            match = "MATCH" if val == expected else "NO MATCH"
            print(f"    REG 0x{addr:02X}: 0x{val:08X}  (expect 0x{expected:08X} {label}) -> {match}")
        except Exception as e:
            print(f"    REG 0x{addr:02X}: ERROR: {e}")

    # ---- Try issuing built-in test ----
    print("\n[4] Attempting built-in test sequence...")
    try:
        # Clear control
        target.fpga_write(0x03, b'\x00\x00\x00\x00')
        time.sleep(0.01)
        # Pulse ctrl[1] = run test
        target.fpga_write(0x03, b'\x02\x00\x00\x00')
        time.sleep(0.01)
        target.fpga_write(0x03, b'\x00\x00\x00\x00')
        time.sleep(0.2)

        # Read status
        raw_status = target.fpga_read(0x05, 4)
        status = int.from_bytes(raw_status, 'little')
        result_valid  = status & 1
        test_complete = (status >> 1) & 1
        pass_count    = (status >> 8) & 0xFF

        print(f"    Status raw:    0x{status:08X}")
        print(f"    result_valid:  {result_valid}")
        print(f"    test_complete: {test_complete}")
        print(f"    pass_count:    {pass_count}/10")

        # Read last result
        raw_result = target.fpga_read(0x04, 4)
        result = int.from_bytes(raw_result, 'little')
        print(f"    Last result:   0x{result:08X}")

    except Exception as e:
        print(f"    Test FAILED: {e}")

    # ---- Try single instruction (Barrett_K(5000)) ----
    print("\n[5] Single instruction test: Barrett_K(5000)...")
    try:
        # Barrett_K: funct3=001, funct7=0000 -> instr = 0x0000107B
        instr = (0 << 25) | (0b001 << 12) | 0x7B  # funct7=0, funct3=1, opcode=0x7B
        rs1 = 5000
        rs2 = 0

        target.fpga_write(0x00, instr.to_bytes(4, 'little'))
        target.fpga_write(0x01, rs1.to_bytes(4, 'little'))
        target.fpga_write(0x02, rs2.to_bytes(4, 'little'))

        # Clear then pulse ctrl[0]
        target.fpga_write(0x03, b'\x00\x00\x00\x00')
        time.sleep(0.01)
        target.fpga_write(0x03, b'\x01\x00\x00\x00')
        time.sleep(0.01)
        target.fpga_write(0x03, b'\x00\x00\x00\x00')
        time.sleep(0.1)

        # Read result
        raw_status = target.fpga_read(0x05, 4)
        status = int.from_bytes(raw_status, 'little')
        raw_result = target.fpga_read(0x04, 4)
        result = int.from_bytes(raw_result, 'little')

        expected = 1671
        match = "PASS" if result == expected else "FAIL"
        print(f"    Instruction:  0x{instr:08X}")
        print(f"    rs1={rs1}, rs2={rs2}")
        print(f"    Status:       0x{status:08X}")
        print(f"    Result:       0x{result:08X} (decimal: {result})")
        print(f"    Expected:     0x{expected:08X} (decimal: {expected})")
        print(f"    Verdict:      {match}")

    except Exception as e:
        print(f"    Single instruction FAILED: {e}")

    # ---- Disconnect ----
    print("\n" + "=" * 60)
    scope.dis()
    print("Done. Board disconnected.")


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description='CW305 Board Probe')
    parser.add_argument('--bitstream', type=str,
                        default='../out/h_v1_cw305.bit')
    parser.add_argument('--no-program', action='store_true')
    args = parser.parse_args()

    probe(bitstream=args.bitstream, program=not args.no_program)
