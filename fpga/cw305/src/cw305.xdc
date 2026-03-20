# =============================================================================
# CW305-A35T Pin Constraints — H_v1 PQC Coprocessor
# =============================================================================
#
# Target:  XC7A35T-2FTG256
# Board:   ChipWhisperer CW305 Artix-7 FPGA target
#
# Fault injection support:
#   - Clock glitch: BUFGMUX selects PLL_CLK1 (N13) or CW HS-IO (N14) via J16
#   - Voltage glitch: SMA X3 crowbar (board-level, trigger sync via IO4/T14)
#   - EMFI: X-Y table mounting holes on CW305 PCB (board-level, trigger sync)
#   - Power analysis: ext_clock (M16) feeds CW ADC for synchronous capture
#
# Adapted from MX coprocessor CW305 project constraints
# =============================================================================


# ==========================
# Clocks
# ==========================

# PLL_CLK1 from CDCE906 PLL Channel 1 (configured to 20 MHz via CW Python API)
set_property -dict { PACKAGE_PIN N13  IOSTANDARD LVCMOS33 } [get_ports { pll_clk1 }]
create_clock -period 50.000 -name pll_clk1 [get_ports { pll_clk1 }]

# CW Husky HS-IO clock input (glitch clock)
set_property -dict { PACKAGE_PIN N14  IOSTANDARD LVCMOS33 } [get_ports { tio_clkin }]
create_clock -period 50.000 -name tio_clkin [get_ports { tio_clkin }]

# SAM3U USB bus clock (96 MHz nominal)
set_property -dict { PACKAGE_PIN F5   IOSTANDARD LVCMOS33 } [get_ports { usb_clk }]
create_clock -period 10.000 -name usb_clk [get_ports { usb_clk }]

# PLL and CW clocks are physically exclusive (muxed by BUFGMUX_CTRL)
set_clock_groups -logically_exclusive -group [get_clocks pll_clk1] -group [get_clocks tio_clkin]

# USB clock is asynchronous to SoC clocks
set_clock_groups -asynchronous -group [get_clocks usb_clk] -group [get_clocks pll_clk1]
set_clock_groups -asynchronous -group [get_clocks usb_clk] -group [get_clocks tio_clkin]

set SOC_TCK 50.0


# ==========================
# Reset — push-button SW4
# ==========================
set_property -dict { PACKAGE_PIN R1   IOSTANDARD LVCMOS33 } [get_ports { rst_n }]
set_false_path -from [get_ports { rst_n }]
set_property CLOCK_DEDICATED_ROUTE FALSE [get_nets rst_n_IBUF]


# ==========================
# DIP Switch S2
# ==========================
set_property -dict { PACKAGE_PIN J16  IOSTANDARD LVCMOS33 } [get_ports { j16_sel }]
set_property -dict { PACKAGE_PIN K16  IOSTANDARD LVCMOS33 } [get_ports { k16_sel }]
set_property -dict { PACKAGE_PIN K15  IOSTANDARD LVCMOS33 } [get_ports { k15_sel }]
set_property -dict { PACKAGE_PIN L14  IOSTANDARD LVCMOS33 } [get_ports { l14_sel }]

set_false_path -from [get_ports { j16_sel k16_sel k15_sel l14_sel }]


# ==========================
# LEDs
# ==========================
set_property -dict { PACKAGE_PIN T2   IOSTANDARD LVCMOS33  DRIVE 8 } [get_ports { led1 }]
set_property -dict { PACKAGE_PIN T3   IOSTANDARD LVCMOS33  DRIVE 8 } [get_ports { led2 }]
set_property -dict { PACKAGE_PIN T4   IOSTANDARD LVCMOS33  DRIVE 8 } [get_ports { led3 }]
set_false_path -to [get_ports { led1 led2 led3 }]


# ==========================
# UART — 20-pin connector
# ==========================
set_property -dict { PACKAGE_PIN P16  IOSTANDARD LVCMOS33 } [get_ports { uart_tx_o }]
set_property -dict { PACKAGE_PIN R16  IOSTANDARD LVCMOS33 } [get_ports { uart_rx_i }]

set_input_delay  -clock pll_clk1 -min [expr { $SOC_TCK * 0.10 }] [get_ports { uart_rx_i }]
set_input_delay  -clock pll_clk1 -max [expr { $SOC_TCK * 0.35 }] [get_ports { uart_rx_i }]
set_output_delay -clock pll_clk1 -min [expr { $SOC_TCK * 0.10 }] [get_ports { uart_tx_o }]
set_output_delay -clock pll_clk1 -max [expr { $SOC_TCK * 0.35 }] [get_ports { uart_tx_o }]


# ==========================
# Trigger — 20-pin connector IO4
# ==========================
set_property -dict { PACKAGE_PIN T14  IOSTANDARD LVCMOS33 } [get_ports { trig_out }]
set_output_delay -clock pll_clk1 -min [expr { $SOC_TCK * 0.10 }] [get_ports { trig_out }]
set_output_delay -clock pll_clk1 -max [expr { $SOC_TCK * 0.35 }] [get_ports { trig_out }]


# ==========================
# ADC sampling clock — ext_clock output
# ==========================
set_property -dict { PACKAGE_PIN M16  IOSTANDARD LVCMOS33 } [get_ports { ext_clock }]
set_false_path -to [get_ports { ext_clock }]


# ==========================
# JTAG — JP3 header
# ==========================
set_property -dict { PACKAGE_PIN A13  IOSTANDARD LVCMOS33 } [get_ports { jtag_tck_i }]
set_property -dict { PACKAGE_PIN B12  IOSTANDARD LVCMOS33 } [get_ports { jtag_tdi_i }]
set_property -dict { PACKAGE_PIN C11  IOSTANDARD LVCMOS33 } [get_ports { jtag_tdo_o }]
set_property -dict { PACKAGE_PIN B15  IOSTANDARD LVCMOS33 } [get_ports { jtag_tms_i }]
set_property -dict { PACKAGE_PIN C14  IOSTANDARD LVCMOS33  PULLUP TRUE } [get_ports { jtag_trst_ni }]

create_clock -period 100.000 -name jtag_tck [get_ports { jtag_tck_i }]
set_clock_groups -asynchronous -group [get_clocks pll_clk1] -group [get_clocks jtag_tck]
set_clock_groups -asynchronous -group [get_clocks tio_clkin] -group [get_clocks jtag_tck]

set_input_delay  -clock jtag_tck -min 5.0  [get_ports { jtag_tdi_i jtag_tms_i }]
set_input_delay  -clock jtag_tck -max 20.0 [get_ports { jtag_tdi_i jtag_tms_i }]
set_output_delay -clock jtag_tck -min 5.0  [get_ports { jtag_tdo_o }]
set_output_delay -clock jtag_tck -max 20.0 [get_ports { jtag_tdo_o }]
set_false_path -from [get_ports { jtag_trst_ni }]

set_property CLOCK_DEDICATED_ROUTE FALSE [get_nets jtag_tck_i]


# ==========================
# Scan chain — JP3 header
# ==========================
set_property -dict { PACKAGE_PIN A12  IOSTANDARD LVCMOS33 } [get_ports { scan_en_i }]
set_property -dict { PACKAGE_PIN A14  IOSTANDARD LVCMOS33 } [get_ports { scan_capture_i }]
set_property -dict { PACKAGE_PIN B14  IOSTANDARD LVCMOS33 } [get_ports { scan_in_i }]
set_property -dict { PACKAGE_PIN C13  IOSTANDARD LVCMOS33 } [get_ports { scan_out_o }]

set_input_delay  -clock pll_clk1 -min [expr { $SOC_TCK * 0.10 }] [get_ports { scan_en_i scan_capture_i scan_in_i }]
set_input_delay  -clock pll_clk1 -max [expr { $SOC_TCK * 0.35 }] [get_ports { scan_en_i scan_capture_i scan_in_i }]
set_output_delay -clock pll_clk1 -min [expr { $SOC_TCK * 0.10 }] [get_ports { scan_out_o }]
set_output_delay -clock pll_clk1 -max [expr { $SOC_TCK * 0.35 }] [get_ports { scan_out_o }]


# ==========================
# SAM3U USB parallel bus
# ==========================
set_property -dict { PACKAGE_PIN A7   IOSTANDARD LVCMOS33 } [get_ports { usb_data[0] }]
set_property -dict { PACKAGE_PIN B6   IOSTANDARD LVCMOS33 } [get_ports { usb_data[1] }]
set_property -dict { PACKAGE_PIN D3   IOSTANDARD LVCMOS33 } [get_ports { usb_data[2] }]
set_property -dict { PACKAGE_PIN E3   IOSTANDARD LVCMOS33 } [get_ports { usb_data[3] }]
set_property -dict { PACKAGE_PIN F3   IOSTANDARD LVCMOS33 } [get_ports { usb_data[4] }]
set_property -dict { PACKAGE_PIN B5   IOSTANDARD LVCMOS33 } [get_ports { usb_data[5] }]
set_property -dict { PACKAGE_PIN K1   IOSTANDARD LVCMOS33 } [get_ports { usb_data[6] }]
set_property -dict { PACKAGE_PIN K2   IOSTANDARD LVCMOS33 } [get_ports { usb_data[7] }]

set_property -dict { PACKAGE_PIN F4   IOSTANDARD LVCMOS33 } [get_ports { usb_addr[0] }]
set_property -dict { PACKAGE_PIN G5   IOSTANDARD LVCMOS33 } [get_ports { usb_addr[1] }]
set_property -dict { PACKAGE_PIN J1   IOSTANDARD LVCMOS33 } [get_ports { usb_addr[2] }]
set_property -dict { PACKAGE_PIN H1   IOSTANDARD LVCMOS33 } [get_ports { usb_addr[3] }]
set_property -dict { PACKAGE_PIN H2   IOSTANDARD LVCMOS33 } [get_ports { usb_addr[4] }]
set_property -dict { PACKAGE_PIN G1   IOSTANDARD LVCMOS33 } [get_ports { usb_addr[5] }]
set_property -dict { PACKAGE_PIN G2   IOSTANDARD LVCMOS33 } [get_ports { usb_addr[6] }]
set_property -dict { PACKAGE_PIN F2   IOSTANDARD LVCMOS33 } [get_ports { usb_addr[7] }]
set_property -dict { PACKAGE_PIN E1   IOSTANDARD LVCMOS33 } [get_ports { usb_addr[8] }]
set_property -dict { PACKAGE_PIN E2   IOSTANDARD LVCMOS33 } [get_ports { usb_addr[9] }]
set_property -dict { PACKAGE_PIN D1   IOSTANDARD LVCMOS33 } [get_ports { usb_addr[10] }]
set_property -dict { PACKAGE_PIN C1   IOSTANDARD LVCMOS33 } [get_ports { usb_addr[11] }]
set_property -dict { PACKAGE_PIN K3   IOSTANDARD LVCMOS33 } [get_ports { usb_addr[12] }]
set_property -dict { PACKAGE_PIN L2   IOSTANDARD LVCMOS33 } [get_ports { usb_addr[13] }]
set_property -dict { PACKAGE_PIN J3   IOSTANDARD LVCMOS33 } [get_ports { usb_addr[14] }]
set_property -dict { PACKAGE_PIN B2   IOSTANDARD LVCMOS33 } [get_ports { usb_addr[15] }]
set_property -dict { PACKAGE_PIN C7   IOSTANDARD LVCMOS33 } [get_ports { usb_addr[16] }]
set_property -dict { PACKAGE_PIN C6   IOSTANDARD LVCMOS33 } [get_ports { usb_addr[17] }]
set_property -dict { PACKAGE_PIN D6   IOSTANDARD LVCMOS33 } [get_ports { usb_addr[18] }]
set_property -dict { PACKAGE_PIN C4   IOSTANDARD LVCMOS33 } [get_ports { usb_addr[19] }]
set_property -dict { PACKAGE_PIN D5   IOSTANDARD LVCMOS33 } [get_ports { usb_addr[20] }]

set_property -dict { PACKAGE_PIN A4   IOSTANDARD LVCMOS33 } [get_ports { usb_rdn }]
set_property -dict { PACKAGE_PIN C2   IOSTANDARD LVCMOS33 } [get_ports { usb_wrn }]
set_property -dict { PACKAGE_PIN A3   IOSTANDARD LVCMOS33 } [get_ports { usb_cen }]
set_property -dict { PACKAGE_PIN A2   IOSTANDARD LVCMOS33 } [get_ports { usb_alen }]

set_input_delay  -clock usb_clk -add_delay 2.000 [get_ports { usb_addr[*] }]
set_input_delay  -clock usb_clk -add_delay 2.000 [get_ports { usb_data[*] }]
set_input_delay  -clock usb_clk -add_delay 2.000 [get_ports { usb_cen usb_rdn usb_wrn }]
set_false_path -to [get_ports { usb_data[*] }]
set_false_path -from [get_ports { usb_alen }]


# ==========================
# Bitstream configuration
# ==========================
set_property BITSTREAM.CONFIG.SPI_BUSWIDTH   1       [current_design]
set_property BITSTREAM.CONFIG.CONFIGFALLBACK ENABLE  [current_design]
set_property CONFIG_VOLTAGE                  3.3     [current_design]
set_property CFGBVS                          VCCO    [current_design]
