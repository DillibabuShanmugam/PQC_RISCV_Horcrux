#!/usr/bin/env python3
"""
H_v1 PQC Coprocessor Fault Injection Campaign on CW305
=======================================================

Runs clock or voltage glitch campaigns against the H_v1 ML-KEM ISE
coprocessor on a CW305 board. Uses the hardcoded test sequence FSM
to verify correct operation under glitch conditions.

Usage:
    python3 run_fi_campaign.py --bitstream path/to/h_v1_cw305.bit
    python3 run_fi_campaign.py --bitstream h_v1_cw305.bit --mode voltage
    python3 run_fi_campaign.py --bitstream h_v1_cw305.bit --widths 40 45 48 --offsets -10 0 10

USB Register Map:
    REG 0x03: control — bit 1: run test sequence
    REG 0x04: result
    REG 0x05: status — bit 0: result valid, bit 1: test complete, [15:8]: pass count
    REG 0x06: magic = 0x48563031 ("HV01")
"""

import chipwhisperer as cw
import json
import time
import argparse
import sys
from datetime import datetime


class H_v1_FI_Campaign:
    """Fault injection campaign manager for H_v1 coprocessor on CW305."""

    MAGIC_HV01 = 0x48563031
    MAGIC_CW05 = 0x43573035
    TEST_COUNT  = 10

    def __init__(self, bitstream, mode='clock'):
        print(f"[*] Initializing CW305 with bitstream: {bitstream}")
        self.scope = cw.scope()
        self.target = cw.target(self.scope, cw.targets.CW305,
                                bsfile=bitstream, force=True)
        self.target.pll.pll_outfreq_set(20e6, 1)
        self.mode = mode
        self.results = []

        # Verify connection
        if not self.verify_magic():
            print("[!] WARNING: Magic register mismatch — FPGA may not be programmed correctly")
        else:
            print("[*] Magic verified: HV01")

    def read_reg(self, addr):
        """Read 4 bytes from USB register at given address."""
        return self.target.fpga_read(addr, 4)

    def write_reg(self, addr, data):
        """Write 32-bit value to USB register at given address."""
        self.target.fpga_write(addr, data.to_bytes(4, 'little'))

    def verify_magic(self):
        """Verify the FPGA is correctly programmed by reading magic register."""
        try:
            magic = int.from_bytes(self.read_reg(0x06), 'little')
            return magic == self.MAGIC_HV01
        except Exception:
            return False

    def run_test_sequence(self):
        """Trigger the hardcoded ML-KEM test sequence and return results."""
        # Write control bit 1 to trigger test sequence
        self.write_reg(0x03, 0x02)
        time.sleep(0.01)

        # Poll for completion (with timeout)
        for _ in range(100):
            status = int.from_bytes(self.read_reg(0x05), 'little')
            test_done = (status >> 1) & 1
            if test_done:
                break
            time.sleep(0.001)

        pass_count = (status >> 8) & 0xFF
        result_valid = status & 1
        result = int.from_bytes(self.read_reg(0x04), 'little')

        # Clear control
        self.write_reg(0x03, 0x00)

        return test_done, pass_count, result

    def setup_glitch(self, width, offset, ext_offset, repeat):
        """Configure glitch parameters on the scope."""
        if self.mode == 'clock':
            self.scope.glitch.clk_src = 'clkgen'
            self.scope.glitch.output = 'clock_xor'
            self.scope.glitch.trigger_src = 'ext_single'
        elif self.mode == 'voltage':
            self.scope.glitch.clk_src = 'clkgen'
            self.scope.glitch.output = 'enable_only'
            self.scope.glitch.trigger_src = 'ext_single'

        self.scope.glitch.width = width
        self.scope.glitch.offset = offset
        self.scope.glitch.ext_offset = ext_offset
        self.scope.glitch.repeat = repeat
        self.scope.arm()

    def classify_result(self, magic_ok, test_done, pass_count):
        """Classify trial outcome."""
        if not magic_ok:
            return 'crash'
        if not test_done:
            return 'hang'
        if pass_count < self.TEST_COUNT:
            return 'fault'
        return 'normal'

    def run_trial(self, width, offset, ext_offset, repeat):
        """Run a single fault injection trial."""
        try:
            self.setup_glitch(width, offset, ext_offset, repeat)
            test_done, pass_count, result = self.run_test_sequence()

            magic_ok = self.verify_magic()
            classification = self.classify_result(magic_ok, test_done, pass_count)

            return {
                'width': width,
                'offset': offset,
                'ext_offset': ext_offset,
                'repeat': repeat,
                'pass_count': pass_count,
                'test_done': test_done,
                'magic_ok': magic_ok,
                'result': hex(result),
                'classification': classification
            }
        except Exception as e:
            return {
                'width': width,
                'offset': offset,
                'ext_offset': ext_offset,
                'repeat': repeat,
                'pass_count': 0,
                'test_done': False,
                'magic_ok': False,
                'result': '0x0',
                'classification': 'error',
                'error': str(e)
            }

    def run_campaign(self, widths, offsets, ext_offsets, repeats):
        """Run full glitch parameter sweep."""
        total = len(widths) * len(offsets) * len(ext_offsets) * len(repeats)
        print(f"\n[*] Starting FI campaign: {total} trials")
        print(f"    Mode: {self.mode}")
        print(f"    Widths: {widths}")
        print(f"    Offsets: {offsets}")
        print(f"    Ext offsets: {ext_offsets}")
        print(f"    Repeats: {repeats}")
        print()

        counts = {'normal': 0, 'fault': 0, 'crash': 0, 'hang': 0, 'error': 0}
        trial_num = 0

        for w in widths:
            for o in offsets:
                for e in ext_offsets:
                    for r in repeats:
                        trial_num += 1
                        trial = self.run_trial(w, o, e, r)
                        self.results.append(trial)
                        counts[trial['classification']] += 1

                        sym = {'normal': '.', 'fault': 'F', 'crash': 'X',
                               'hang': 'H', 'error': 'E'}
                        c = trial['classification']
                        print(f"  [{trial_num:4d}/{total}] w={w:5.1f} o={o:5.1f} "
                              f"ext={e:6d} rep={r:2d}: {sym.get(c, '?')} "
                              f"{c} ({trial['pass_count']}/{self.TEST_COUNT})")

                        # If crash, try to recover
                        if c in ('crash', 'error'):
                            try:
                                self.target.pll.pll_outfreq_set(20e6, 1)
                                time.sleep(0.1)
                            except Exception:
                                print("  [!] Recovery failed — may need reprogram")

        print(f"\n[*] Campaign complete: {total} trials")
        print(f"    Normal: {counts['normal']}")
        print(f"    Faults: {counts['fault']}")
        print(f"    Crashes: {counts['crash']}")
        print(f"    Hangs: {counts['hang']}")
        print(f"    Errors: {counts['error']}")

        return self.results

    def save_results(self, path):
        """Save campaign results to JSON file."""
        report = {
            'timestamp': datetime.now().isoformat(),
            'mode': self.mode,
            'test_count': self.TEST_COUNT,
            'total_trials': len(self.results),
            'summary': {
                'normal': sum(1 for r in self.results if r['classification'] == 'normal'),
                'fault':  sum(1 for r in self.results if r['classification'] == 'fault'),
                'crash':  sum(1 for r in self.results if r['classification'] == 'crash'),
                'hang':   sum(1 for r in self.results if r['classification'] == 'hang'),
                'error':  sum(1 for r in self.results if r['classification'] == 'error'),
            },
            'trials': self.results
        }

        with open(path, 'w') as f:
            json.dump(report, f, indent=2)
        print(f"[*] Results saved: {path}")

    def disconnect(self):
        """Clean disconnect from hardware."""
        try:
            self.scope.dis()
            self.target.dis()
        except Exception:
            pass


def main():
    parser = argparse.ArgumentParser(
        description='H_v1 PQC Coprocessor Fault Injection Campaign')
    parser.add_argument('--bitstream', required=True,
                        help='Path to h_v1_cw305.bit')
    parser.add_argument('--mode', default='clock',
                        choices=['clock', 'voltage'],
                        help='Glitch mode (default: clock)')
    parser.add_argument('--widths', nargs='+', type=float,
                        default=[40, 45, 48],
                        help='Glitch widths (default: 40 45 48)')
    parser.add_argument('--offsets', nargs='+', type=float,
                        default=[-10, 0, 10],
                        help='Glitch offsets (default: -10 0 10)')
    parser.add_argument('--ext-offsets', nargs='+', type=int,
                        default=[500, 5000, 20000],
                        help='External offsets in cycles (default: 500 5000 20000)')
    parser.add_argument('--repeats', nargs='+', type=int,
                        default=[1, 3, 5],
                        help='Glitch repeat counts (default: 1 3 5)')
    parser.add_argument('--output', default='fi/results/fi_campaign.json',
                        help='Output JSON path')
    args = parser.parse_args()

    campaign = H_v1_FI_Campaign(args.bitstream, args.mode)
    try:
        campaign.run_campaign(args.widths, args.offsets, args.ext_offsets,
                              args.repeats)
        campaign.save_results(args.output)
    finally:
        campaign.disconnect()


if __name__ == '__main__':
    main()
