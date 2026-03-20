#!/usr/bin/env python3
"""
Compare golden vs faulted bitstream readbacks for root-cause analysis
=====================================================================

Reads two binary readback files from JTAG readback, XORs them word-by-word,
and maps bit-flips to FPGA resources (CLB, BRAM, DSP, IOB) and estimated
H_v1 coprocessor modules.

Usage:
    python3 compare_bitstreams.py --golden golden.bin --faulted faulted.bin
    python3 compare_bitstreams.py --golden golden.bin --faulted faulted.bin --output report.json

Adapted from cw305_jtag_readback/parse_bitstream_detailed.py
"""

import struct
import json
import argparse
import sys


# =============================================================================
# XC7A35T Configuration Memory Constants
# =============================================================================

WORDS_PER_FRAME = 101
TOTAL_FRAMES_APPROX = 5420  # Approximate for XC7A35T

# XC7A35T column types (simplified layout for root-cause mapping)
COLUMN_MAP = {
    0:  'IOB_L',   1:  'CLB',    2:  'CLB',    3:  'CLB',    4:  'CLB',
    5:  'BRAM',    6:  'CLB',    7:  'CLB',    8:  'CLB',    9:  'CLB',
    10: 'CLB',    11: 'DSP',    12: 'CLB',    13: 'CLB',    14: 'CLB',
    15: 'CLB',    16: 'CLK',    17: 'CLB',    18: 'CLB',    19: 'CLB',
    20: 'CLB',    21: 'BRAM',   22: 'CLB',    23: 'CLB',    24: 'DSP',
    25: 'CLB',    26: 'CLB',    27: 'CLB',    28: 'CLB',    29: 'CLB',
    30: 'IOB_R',  31: 'NULL'
}

# H_v1 coprocessor module mapping (approximate placement regions)
# These ranges correspond to column indices where each module is likely placed
MODULE_MAP = {
    (1, 5):   'H_v1_ISE_Core',
    (5, 6):   'BRAM_Bank0',
    (6, 11):  'H_v1_Keccak_CBD',
    (12, 16): 'H_v1_Mod_Karatsuba',
    (17, 21): 'H_v1_Compress_GF',
    (21, 22): 'BRAM_Bank1',
    (22, 26): 'H_v1_FSM_Control',
    (26, 30): 'USB_Interface',
}

# CLB minor frame content (per Project X-Ray documentation)
CLB_MINOR_DESC = {
    range(0, 26):  'INT routing/interconnect',
    range(26, 30): 'Slice X1 LUT INIT values',
    range(30, 32): 'FF init, control sets, carry chain',
    range(32, 36): 'Slice X0 LUT INIT values',
}


def get_module(col):
    """Map column index to estimated H_v1 module."""
    for (lo, hi), name in MODULE_MAP.items():
        if lo <= col < hi:
            return name
    return 'Unknown'


def get_clb_resource(minor):
    """Describe what a CLB minor frame controls."""
    for r, desc in CLB_MINOR_DESC.items():
        if minor in r:
            return desc
    return 'Unknown'


# =============================================================================
# Readback File I/O
# =============================================================================

def read_bin(path):
    """Read binary readback file as array of 32-bit big-endian words."""
    with open(path, 'rb') as f:
        data = f.read()
    word_count = len(data) // 4
    words = struct.unpack(f'>{word_count}I', data[:word_count * 4])
    return list(words)


# =============================================================================
# Comparison Engine
# =============================================================================

def compare(golden_path, faulted_path, output_path):
    """Compare golden vs faulted readback and produce analysis report."""
    golden = read_bin(golden_path)
    faulted = read_bin(faulted_path)

    if len(golden) != len(faulted):
        print(f"WARNING: Size mismatch: golden={len(golden)} words, "
              f"faulted={len(faulted)} words")
        min_len = min(len(golden), len(faulted))
        golden = golden[:min_len]
        faulted = faulted[:min_len]

    diffs = []
    total_bits = 0
    module_bits = {}

    for i in range(len(golden)):
        if golden[i] != faulted[i]:
            xor = golden[i] ^ faulted[i]
            bits = bin(xor).count('1')
            total_bits += bits

            frame = i // WORDS_PER_FRAME
            word = i % WORDS_PER_FRAME

            # Estimate column from frame index (simplified)
            # Real mapping requires FAR address knowledge
            col = (frame // 50) % 32
            col_type = COLUMN_MAP.get(col, 'UNK')
            module = get_module(col)

            # Track bits per module
            module_bits[module] = module_bits.get(module, 0) + bits

            # CLB sub-resource info
            resource = ''
            if col_type == 'CLB':
                minor = frame % 36
                resource = get_clb_resource(minor)

            diffs.append({
                'global_word': i,
                'frame': frame,
                'word_in_frame': word,
                'golden': f'0x{golden[i]:08X}',
                'faulted': f'0x{faulted[i]:08X}',
                'xor': f'0x{xor:08X}',
                'bits_flipped': bits,
                'column': col,
                'col_type': col_type,
                'module': module,
                'resource': resource
            })

    # Build report
    report = {
        'golden': golden_path,
        'faulted': faulted_path,
        'total_words': len(golden),
        'total_frames': len(golden) // WORDS_PER_FRAME,
        'words_differ': len(diffs),
        'total_bits_flipped': total_bits,
        'bits_by_module': module_bits,
        'bits_by_col_type': {},
        'diffs': diffs
    }

    # Aggregate by column type
    col_type_bits = {}
    for d in diffs:
        ct = d['col_type']
        col_type_bits[ct] = col_type_bits.get(ct, 0) + d['bits_flipped']
    report['bits_by_col_type'] = col_type_bits

    # Save report
    with open(output_path, 'w') as f:
        json.dump(report, f, indent=2)

    # Print summary
    print(f"\n{'='*60}")
    print(f"  Golden vs Faulted Bitstream Comparison")
    print(f"{'='*60}")
    print(f"  Golden:  {golden_path}")
    print(f"  Faulted: {faulted_path}")
    print(f"  Total words: {len(golden)}")
    print(f"  Words differ: {len(diffs)}")
    print(f"  Total bits flipped: {total_bits}")

    if module_bits:
        print(f"\n  Bit flips by H_v1 module:")
        for m, b in sorted(module_bits.items(), key=lambda x: -x[1]):
            bar = '#' * min(b, 40)
            print(f"    {m:<24s}: {b:5d} bits  {bar}")

    if col_type_bits:
        print(f"\n  Bit flips by FPGA resource:")
        for ct, b in sorted(col_type_bits.items(), key=lambda x: -x[1]):
            print(f"    {ct:<8s}: {b:5d} bits")

    if diffs:
        print(f"\n  First 10 differences:")
        for d in diffs[:10]:
            print(f"    Frame {d['frame']:5d}, Word {d['word_in_frame']:3d}: "
                  f"{d['golden']} -> {d['faulted']} "
                  f"({d['bits_flipped']} bits) [{d['module']}]"
                  f"{' — ' + d['resource'] if d['resource'] else ''}")
        if len(diffs) > 10:
            print(f"    ... and {len(diffs) - 10} more")

    print(f"\n  Report saved: {output_path}")
    print(f"{'='*60}")

    return report


# =============================================================================
# Main
# =============================================================================

def main():
    parser = argparse.ArgumentParser(
        description='Compare golden vs faulted bitstream readbacks')
    parser.add_argument('--golden', required=True,
                        help='Path to golden readback .bin file')
    parser.add_argument('--faulted', required=True,
                        help='Path to faulted readback .bin file')
    parser.add_argument('--output', default='readback/results/comparison.json',
                        help='Output JSON report path')
    args = parser.parse_args()

    compare(args.golden, args.faulted, args.output)


if __name__ == '__main__':
    main()
