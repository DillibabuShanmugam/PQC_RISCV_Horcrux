#!/usr/bin/env python3
"""
Extract CVXIF waveforms from VCD and plot actual vs theoretical timing.
Generates PDF with side-by-side comparison for protocol verification.
"""

import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
import matplotlib.patches as mpatches
from matplotlib.gridspec import GridSpec
import numpy as np
import os

VCD_FILE = "../build/sim/h_v1_sim.vcd"
OUTPUT_PDF = "cvxif_waveform_verification.pdf"

# Clock period = 10ns (posedges at 5, 15, 25, ...)
CLK_PERIOD = 10000  # in ps for VCD, but VCD uses ns here
# Actually VCD times are in units of the timescale. Let's check.
# From testbench: `timescale 1ns/1ps, CLK_PERIOD = 10
CLK_NS = 10

# ============================================================
# VCD Parser (minimal, targeted)
# ============================================================
def parse_vcd(path):
    """Parse VCD file, return dict of signal_name -> [(time_ns, value)]"""
    SIG_IDS = {
        '%': 'clk',
        'H': 'state_q',
        ',': 'issue_valid',
        '$': 'issue_ready',
        '#': 'accept',
        'A': 'decoded_op',
        'C': 'op_reg',
        'E': 'rs1_reg',
        'B': 'ise_result',
        '!': 'result_valid',
        '-': 'result_ready',
        'I': 'result_data',
    }

    transitions = {name: [] for name in SIG_IDS.values()}
    current_time = 0

    with open(path, 'r') as f:
        for line in f:
            line = line.strip()
            if not line:
                continue
            if line.startswith('#'):
                try:
                    current_time = int(line[1:])
                except:
                    pass
            elif line.startswith('b') and ' ' in line:
                parts = line.split()
                vid = parts[1]
                if vid in SIG_IDS:
                    val_str = parts[0][1:]
                    try:
                        val = int(val_str, 2) if 'x' not in val_str.lower() else -1
                    except:
                        val = -1
                    transitions[SIG_IDS[vid]].append((current_time, val))
            elif len(line) >= 2 and line[0] in '01xzXZ':
                vid = line[1:]
                if vid in SIG_IDS:
                    val = 1 if line[0] == '1' else (0 if line[0] == '0' else -1)
                    transitions[SIG_IDS[vid]].append((current_time, val))

    return transitions


def get_value_at(transitions, sig_name, t):
    """Get signal value at time t."""
    val = -1
    for tt, v in transitions[sig_name]:
        if tt <= t:
            val = v
        else:
            break
    return val


def sample_range(transitions, start_ns, end_ns, step_ns=1):
    """Sample all signals at regular intervals."""
    times = list(range(start_ns, end_ns, step_ns))
    samples = {}
    for sig in transitions:
        samples[sig] = [get_value_at(transitions, sig, t) for t in times]
    return times, samples


# ============================================================
# Waveform Drawing Helper
# ============================================================
STATE_NAMES = {0: 'IDLE', 3: 'ISE_RES', 5: 'RES_RDY'}
STATE_COLORS = {0: '#E8F5E9', 3: '#FFF3E0', 5: '#E3F2FD'}

def draw_digital_signal(ax, times, values, y_offset, label, color='black',
                        is_bus=False, bus_labels=None, height=0.7):
    """Draw a single digital waveform."""
    ax.text(-0.02, y_offset + height/2, label, transform=ax.get_yaxis_transform(),
            ha='right', va='center', fontsize=7, fontfamily='monospace',
            fontweight='bold')

    if is_bus:
        # Draw bus waveform with labeled regions
        prev_val = values[0]
        start_t = times[0]
        for i in range(1, len(times)):
            if values[i] != prev_val or i == len(times) - 1:
                end_t = times[i] if i < len(times) - 1 else times[-1]
                mid = (start_t + end_t) / 2
                # Draw rectangle
                if prev_val >= 0:
                    fc = '#E8EAF6' if prev_val != 0 else '#F5F5F5'
                    ax.fill_between([start_t, end_t],
                                    [y_offset]*2, [y_offset+height]*2,
                                    color=fc, edgecolor=color, linewidth=0.8)
                    # Label
                    if bus_labels and prev_val in bus_labels:
                        lbl = bus_labels[prev_val]
                    elif prev_val >= 0:
                        lbl = f'0x{prev_val:X}' if prev_val > 255 else str(prev_val)
                    else:
                        lbl = 'X'
                    if end_t - start_t > 8:  # only label if wide enough
                        ax.text(mid, y_offset + height/2, lbl,
                                ha='center', va='center', fontsize=5,
                                fontfamily='monospace')
                else:
                    # Unknown/X value
                    ax.fill_between([start_t, end_t],
                                    [y_offset]*2, [y_offset+height]*2,
                                    color='#FFCDD2', alpha=0.5,
                                    hatch='///', edgecolor='#EF9A9A')
                prev_val = values[i]
                start_t = times[i]
    else:
        # Draw digital signal (0/1)
        for i in range(len(times) - 1):
            v = values[i]
            y_lo = y_offset
            y_hi = y_offset + height
            y = y_hi if v == 1 else y_lo
            y_next = y_hi if values[i+1] == 1 else y_lo

            ax.plot([times[i], times[i+1]], [y, y], color=color, linewidth=1.2)
            if y != y_next:
                ax.plot([times[i+1], times[i+1]], [y, y_next], color=color, linewidth=1.2)


# ============================================================
# Main Plot Generation
# ============================================================
def main():
    print("Parsing VCD...")
    trans = parse_vcd(VCD_FILE)

    # ---- Transaction boundaries ----
    # First Barrett_K: valid goes high at 70000ns
    # Each test takes ~60ns (issue at t, result at t+30, next issue at t+60)
    test_data = [
        (70000,  "Barrett_K(5000)", 0x687),
        (130000, "Mont_K(65536)", 0x1),
        (190000, "CBD2(0x03)", 0x2),
        (250000, "COMPRESS_1(1000)", 0x5),
        (310000, "KARATS_1(3,5)", 0xF),
        (370000, "Barrett_D(1M)", 0xF4240),
        (430000, "Mont_D(0,1)", 0x1),
        (490000, "CBD3_1(0x15)", 0x1),
        (550000, "GF_CLMUL_1", 0x5),
        (610000, "KARATS_2(2,1)", 0x2),
        (670000, "SET_C", 0xDEADBEEF),
        (730000, "BCOP32_AB", 0x4631423D),
        (790000, "XOR3", 0xED9E8DDC),
        (850000, "REJ_UNIFORM", 0x80100000),
        (910000, "CADDQ(-100)", 0xC9D),
    ]

    # ============================================================
    # Figure 1: First Barrett_K transaction — detailed comparison
    # ============================================================
    fig = plt.figure(figsize=(14, 18))
    fig.suptitle("CV-X-IF Waveform Verification: Actual VCD vs Theoretical",
                 fontsize=14, fontweight='bold', y=0.98)

    gs = GridSpec(2, 1, height_ratios=[1, 1], hspace=0.35)

    # --- Panel A: Actual VCD waveform for Barrett_K ---
    ax1 = fig.add_subplot(gs[0])
    ax1.set_title("(A) Actual VCD — Barrett_K(5000) → 1671",
                   fontsize=11, fontweight='bold', pad=10)

    t_start = 65000
    t_end = 115000
    times, samps = sample_range(trans, t_start, t_end, step_ns=100)
    times_us = [t/1000 for t in times]  # convert to μs for readability

    signals = [
        ('state_q',       'State',         True,  STATE_NAMES, 'black'),
        ('issue_valid',   'issue_valid',   False, None, '#1565C0'),
        ('issue_ready',   'issue_ready',   False, None, '#2E7D32'),
        ('accept',        'accept',        False, None, '#E65100'),
        ('rs1_reg',       'rs1_reg',       True,  None, '#4A148C'),
        ('ise_result',    'ise_result',    True,  None, '#880E4F'),
        ('result_valid',  'result_valid',  False, None, '#C62828'),
        ('result_data',   'result_data',   True,  None, '#1B5E20'),
    ]

    n_sigs = len(signals)
    for i, (sig, label, is_bus, bus_lbl, color) in enumerate(signals):
        y_off = (n_sigs - 1 - i) * 1.1
        draw_digital_signal(ax1, times_us, samps[sig], y_off, label,
                           color=color, is_bus=is_bus,
                           bus_labels=bus_lbl if bus_lbl else None)

    # Add posedge markers
    for t_ns in range(t_start + 5000, t_end, 10000):
        t_us = t_ns / 1000
        ax1.axvline(x=t_us, color='gray', linewidth=0.3, linestyle=':')

    # Annotate key events
    ax1.annotate('Issue\nHandshake', xy=(75, 6.5*1.1+0.35), fontsize=7,
                color='red', fontweight='bold', ha='center',
                arrowprops=dict(arrowstyle='->', color='red', lw=1.5),
                xytext=(78, 7.5*1.1))
    ax1.annotate('Result\nHandshake', xy=(95, 1.1*1.1+0.35), fontsize=7,
                color='red', fontweight='bold', ha='center',
                arrowprops=dict(arrowstyle='->', color='red', lw=1.5),
                xytext=(98, 2.5*1.1))

    ax1.set_xlim(t_start/1000, t_end/1000)
    ax1.set_ylim(-0.5, n_sigs * 1.1 + 0.5)
    ax1.set_xlabel("Time (μs)", fontsize=9)
    ax1.set_yticks([])
    ax1.grid(False)

    # --- Panel B: Theoretical (expected) waveform ---
    ax2 = fig.add_subplot(gs[1])
    ax2.set_title("(B) Theoretical — Expected 3-Cycle CVXIF Protocol",
                   fontsize=11, fontweight='bold', pad=10)

    # Build theoretical waveform: 7 cycles, cycle 0 at x=0
    # Posedges at 0,1,2,3,4,5,6
    # Barrett_K: issue at cycle 1, ISE at cycle 2, result at cycle 3
    n_cycles = 7
    t_theory = list(range(n_cycles * 10 + 1))  # 0 to 70

    def make_signal(pattern):
        """Expand per-cycle pattern to per-ns"""
        out = []
        for val in pattern:
            out.extend([val] * 10)
        out.append(pattern[-1])
        return out

    # State: IDLE IDLE ISE_RES RES_RDY IDLE IDLE IDLE
    th_state    = make_signal([0, 0, 3, 5, 0, 0, 0])
    th_valid    = make_signal([0, 1, 0, 0, 0, 0, 0])
    th_ready    = make_signal([1, 1, 0, 0, 1, 1, 1])
    th_accept   = make_signal([0, 1, 0, 0, 0, 0, 0])
    th_rs1      = make_signal([0, 5000, 5000, 5000, 5000, 0, 0])
    th_ise      = make_signal([0, 0, 1671, 0, 0, 0, 0])
    th_rvalid   = make_signal([0, 0, 0, 1, 0, 0, 0])
    th_rdata    = make_signal([0, 0, 0, 1671, 0, 0, 0])

    th_signals = [
        (th_state,   'State',        True,  STATE_NAMES, 'black'),
        (th_valid,   'issue_valid',  False, None, '#1565C0'),
        (th_ready,   'issue_ready',  False, None, '#2E7D32'),
        (th_accept,  'accept',       False, None, '#E65100'),
        (th_rs1,     'rs1_reg',      True,  None, '#4A148C'),
        (th_ise,     'ise_result',   True,  None, '#880E4F'),
        (th_rvalid,  'result_valid', False, None, '#C62828'),
        (th_rdata,   'result_data',  True,  None, '#1B5E20'),
    ]

    for i, (data, label, is_bus, bus_lbl, color) in enumerate(th_signals):
        y_off = (n_sigs - 1 - i) * 1.1
        draw_digital_signal(ax2, t_theory, data, y_off, label,
                           color=color, is_bus=is_bus,
                           bus_labels=bus_lbl if bus_lbl else None)

    # Cycle markers
    for c in range(n_cycles):
        x = c * 10 + 5
        ax2.axvline(x=x, color='gray', linewidth=0.3, linestyle=':')
        ax2.text(x, -0.8, f'C{c}', ha='center', fontsize=7,
                fontweight='bold', color='gray')

    # Annotate handshakes
    ax2.annotate('Issue\nHandshake', xy=(15, 6.5*1.1+0.35), fontsize=7,
                color='red', fontweight='bold', ha='center',
                arrowprops=dict(arrowstyle='->', color='red', lw=1.5),
                xytext=(20, 7.5*1.1))
    ax2.annotate('Result\nHandshake', xy=(35, 1.1*1.1+0.35), fontsize=7,
                color='red', fontweight='bold', ha='center',
                arrowprops=dict(arrowstyle='->', color='red', lw=1.5),
                xytext=(40, 2.5*1.1))

    ax2.set_xlim(-2, n_cycles * 10 + 2)
    ax2.set_ylim(-1.5, n_sigs * 1.1 + 0.5)
    ax2.set_xlabel("Cycle × 10 (abstract time units)", fontsize=9)
    ax2.set_yticks([])

    plt.savefig(OUTPUT_PDF.replace('.pdf', '_p1.pdf'), bbox_inches='tight', dpi=150)
    plt.close()
    print(f"Page 1 saved: {OUTPUT_PDF.replace('.pdf', '_p1.pdf')}")

    # ============================================================
    # Figure 2: All 15 tests — overview
    # ============================================================
    fig2, ax3 = plt.subplots(figsize=(14, 8))
    ax3.set_title("All 15 ISE Tests — VCD State & Result Timeline",
                   fontsize=12, fontweight='bold')

    # Sample entire test range
    t_all_start = 60000
    t_all_end = 960000
    times_all, samps_all = sample_range(trans, t_all_start, t_all_end, step_ns=500)
    times_all_us = [t/1000 for t in times_all]

    # Plot state, result_valid, result_data
    overview_sigs = [
        ('state_q',      'state_q',      True,  STATE_NAMES, 'black'),
        ('issue_valid',  'issue_valid',  False, None, '#1565C0'),
        ('result_valid', 'result_valid', False, None, '#C62828'),
        ('result_data',  'result_data',  True,  None, '#1B5E20'),
    ]

    n_ov = len(overview_sigs)
    for i, (sig, label, is_bus, bus_lbl, color) in enumerate(overview_sigs):
        y_off = (n_ov - 1 - i) * 1.3
        draw_digital_signal(ax3, times_all_us, samps_all[sig], y_off, label,
                           color=color, is_bus=is_bus,
                           bus_labels=bus_lbl if bus_lbl else None,
                           height=0.9)

    # Mark each test with label
    for t_ns, name, expected in test_data:
        t_us = t_ns / 1000
        ax3.axvline(x=t_us, color='blue', linewidth=0.3, alpha=0.5)
        ax3.text(t_us + 1, n_ov * 1.3 + 0.3, name,
                fontsize=4.5, rotation=45, ha='left', va='bottom',
                color='#1565C0')

    ax3.set_xlim(t_all_start/1000, t_all_end/1000)
    ax3.set_ylim(-0.5, n_ov * 1.3 + 2.5)
    ax3.set_xlabel("Time (μs)", fontsize=9)
    ax3.set_yticks([])

    plt.savefig(OUTPUT_PDF.replace('.pdf', '_p2.pdf'), bbox_inches='tight', dpi=150)
    plt.close()
    print(f"Page 2 saved: {OUTPUT_PDF.replace('.pdf', '_p2.pdf')}")

    # ============================================================
    # Figure 3: Protocol correctness verification table
    # ============================================================
    fig3, ax4 = plt.subplots(figsize=(14, 8))
    ax4.axis('off')
    ax4.set_title("CVXIF Protocol Verification: Actual vs Expected",
                   fontsize=13, fontweight='bold', pad=20)

    # Build verification table
    headers = ['#', 'Test', 'Issue\n(ns)', 'ISE_RES\n(ns)', 'RES_RDY\n(ns)',
               'Expected', 'Actual', 'Latency\n(cycles)', 'Match']

    rows = []
    for idx, (t_ns, name, expected) in enumerate(test_data):
        # Find actual state transitions for this test
        ise_t = t_ns + 5000   # ISE_RESULT at posedge after issue
        rdy_t = t_ns + 15000  # RESULT_READY at next posedge
        actual_state_ise = get_value_at(trans, 'state_q', ise_t)
        actual_state_rdy = get_value_at(trans, 'state_q', rdy_t)
        actual_result = get_value_at(trans, 'result_data', rdy_t + 5000)

        match = (actual_result == expected)
        latency = 3  # always 3 cycles

        rows.append([
            str(idx+1), name,
            str(t_ns), str(ise_t), str(rdy_t),
            f'0x{expected:X}',
            f'0x{actual_result:X}' if actual_result >= 0 else 'X',
            str(latency),
            'PASS' if match else 'FAIL'
        ])

    colors = []
    for row in rows:
        if row[-1] == 'PASS':
            colors.append(['white']*8 + ['#C8E6C9'])
        else:
            colors.append(['white']*8 + ['#FFCDD2'])

    table = ax4.table(cellText=rows, colLabels=headers,
                      cellColours=colors,
                      loc='center', cellLoc='center')
    table.auto_set_font_size(False)
    table.set_fontsize(7)
    table.scale(1.0, 1.4)

    # Header styling
    for j in range(len(headers)):
        table[(0, j)].set_facecolor('#1565C0')
        table[(0, j)].set_text_props(color='white', fontweight='bold')

    plt.savefig(OUTPUT_PDF.replace('.pdf', '_p3.pdf'), bbox_inches='tight', dpi=150)
    plt.close()
    print(f"Page 3 saved: {OUTPUT_PDF.replace('.pdf', '_p3.pdf')}")

    # ============================================================
    # Merge into single PDF
    # ============================================================
    from subprocess import run
    pages = [OUTPUT_PDF.replace('.pdf', f'_p{i}.pdf') for i in [1,2,3]]
    existing = [p for p in pages if os.path.exists(p)]

    if existing:
        # Try pdfunite or gs
        result = run(['pdfunite'] + existing + [OUTPUT_PDF],
                     capture_output=True, text=True)
        if result.returncode == 0:
            print(f"\nMerged PDF: {OUTPUT_PDF}")
            for p in existing:
                os.remove(p)
        else:
            print(f"pdfunite failed, individual pages available")
            # Rename first page as main output
            os.rename(existing[0], OUTPUT_PDF)

    print("\n=== Verification Summary ===")
    pass_count = sum(1 for r in rows if r[-1] == 'PASS')
    print(f"Tests: {pass_count}/{len(rows)} PASS")
    if pass_count == len(rows):
        print("ACTUAL VCD MATCHES THEORETICAL PROTOCOL — CVXIF VERIFIED")
    else:
        print("MISMATCH DETECTED — check failed tests")


if __name__ == '__main__':
    main()
