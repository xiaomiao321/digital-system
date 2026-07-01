# ============================================================
# constrain.xdc - Pin constraints for MP3-TF-16P Controller
# Board: EGO1 (e-elements)   FPGA: XC7A35T-1CSG324C
# ============================================================

# ------------------------------------------------------------
# Clock: 100 MHz system oscillator (P17)
# ------------------------------------------------------------
set_property PACKAGE_PIN P17 [get_ports clk]
set_property IOSTANDARD LVCMOS33 [get_ports clk]
create_clock -period 10.000 -name sys_clk [get_ports clk]

# ------------------------------------------------------------
# Reset: slide switch SW7 (R1), active-low.
#   SW7 = 1 (up)   -> normal operation
#   SW7 = 0 (down) -> hold reset   (flip down then up to restart)
# NOTE: SW7 must be UP for the player to run.
# ------------------------------------------------------------
set_property PACKAGE_PIN R1 [get_ports rst_n]
set_property IOSTANDARD LVCMOS33 [get_ports rst_n]

# ------------------------------------------------------------
# Control push-buttons S0-S4 (active-high: pressed = 1)
#   S0 (PB0, R11) -> btn_next      Next track
#   S1 (PB1, R17) -> btn_vol_down  Volume -
#   S2 (PB2, R15) -> btn_play      Play / Pause toggle
#   S3 (PB3, V1)  -> btn_prev      Previous track
#   S4 (PB4, U4)  -> btn_vol_up    Volume +
# ------------------------------------------------------------
set_property PACKAGE_PIN R11 [get_ports btn_next]
set_property PACKAGE_PIN R17 [get_ports btn_vol_down]
set_property PACKAGE_PIN R15 [get_ports btn_play]
set_property PACKAGE_PIN V1  [get_ports btn_prev]
set_property PACKAGE_PIN U4  [get_ports btn_vol_up]
set_property IOSTANDARD LVCMOS33 [get_ports {btn_play btn_next btn_prev btn_vol_up btn_vol_down}]

# ------------------------------------------------------------
# UART TX to MP3-TF-16P module RX pin.
# Routed to J5 GPIO header pin 32 (IO_L18N = G17) so a jumper
# wire can be plugged straight into the module.
#   J5.pin32 (G17)  ->  MP3-TF-16P  RX
#   GND             ->  MP3-TF-16P  GND
# ------------------------------------------------------------
set_property PACKAGE_PIN G17 [get_ports tx]
set_property IOSTANDARD LVCMOS33 [get_ports tx]

# ------------------------------------------------------------
# On-board status LEDs D0..D15
#   led[0]    D0  ready (init done)
#   led[1]    D1  playing / paused
#   led[2]    D2  TX active (frame being sent)
#   led[7:3]  D3..D7  unused (off)
#   led[15:8] D8..D15 last YX5200 command byte (hex)
# ------------------------------------------------------------
set_property PACKAGE_PIN F6 [get_ports {led[0]}]
set_property PACKAGE_PIN G4 [get_ports {led[1]}]
set_property PACKAGE_PIN G3 [get_ports {led[2]}]
set_property PACKAGE_PIN J4 [get_ports {led[3]}]
set_property PACKAGE_PIN H4 [get_ports {led[4]}]
set_property PACKAGE_PIN J3 [get_ports {led[5]}]
set_property PACKAGE_PIN J2 [get_ports {led[6]}]
set_property PACKAGE_PIN K2 [get_ports {led[7]}]
set_property PACKAGE_PIN K1 [get_ports {led[8]}]
set_property PACKAGE_PIN H6 [get_ports {led[9]}]
set_property PACKAGE_PIN H5 [get_ports {led[10]}]
set_property PACKAGE_PIN J5 [get_ports {led[11]}]
set_property PACKAGE_PIN K6 [get_ports {led[12]}]
set_property PACKAGE_PIN L1 [get_ports {led[13]}]
set_property PACKAGE_PIN M1 [get_ports {led[14]}]
set_property PACKAGE_PIN K3 [get_ports {led[15]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led[0] led[1] led[2] led[3] led[4] led[5] led[6] led[7] led[8] led[9] led[10] led[11] led[12] led[13] led[14] led[15]}]

# ------------------------------------------------------------
# 7-segment display (EGO1 display group 0) - shows track number
#   segments  seg[0..7] = CA CB CC CD CE CF CG DP  (active-high)
#   digit sel sel[0..3] = LED_BIT1..4              (active-high, sel[0]=leftmost)
# ------------------------------------------------------------
set_property PACKAGE_PIN B4 [get_ports {seg[0]}]
set_property PACKAGE_PIN A4 [get_ports {seg[1]}]
set_property PACKAGE_PIN A3 [get_ports {seg[2]}]
set_property PACKAGE_PIN B1 [get_ports {seg[3]}]
set_property PACKAGE_PIN A1 [get_ports {seg[4]}]
set_property PACKAGE_PIN B3 [get_ports {seg[5]}]
set_property PACKAGE_PIN B2 [get_ports {seg[6]}]
set_property PACKAGE_PIN D5 [get_ports {seg[7]}]
set_property PACKAGE_PIN G2 [get_ports {sel[0]}]
set_property PACKAGE_PIN C2 [get_ports {sel[1]}]
set_property PACKAGE_PIN C1 [get_ports {sel[2]}]
set_property PACKAGE_PIN H1 [get_ports {sel[3]}]
set_property IOSTANDARD LVCMOS33 [get_ports {seg[0] seg[1] seg[2] seg[3] seg[4] seg[5] seg[6] seg[7] sel[0] sel[1] sel[2] sel[3]}]
