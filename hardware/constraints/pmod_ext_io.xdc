## 8 nut nhan ngoai tren Pmod JA (dau chung GND, PULLUP noi -> nhan = 0)
set_property -dict { PACKAGE_PIN G13 IOSTANDARD LVCMOS33 PULLUP true } [get_ports { ext_btn_tri_i[0] }]; # JA1: 1^
set_property -dict { PACKAGE_PIN B11 IOSTANDARD LVCMOS33 PULLUP true } [get_ports { ext_btn_tri_i[1] }]; # JA2: 2^
set_property -dict { PACKAGE_PIN A11 IOSTANDARD LVCMOS33 PULLUP true } [get_ports { ext_btn_tri_i[2] }]; # JA3: 3^
set_property -dict { PACKAGE_PIN D12 IOSTANDARD LVCMOS33 PULLUP true } [get_ports { ext_btn_tri_i[3] }]; # JA4: 2v
set_property -dict { PACKAGE_PIN D13 IOSTANDARD LVCMOS33 PULLUP true } [get_ports { ext_btn_tri_i[4] }]; # JA7: 3v
set_property -dict { PACKAGE_PIN B18 IOSTANDARD LVCMOS33 PULLUP true } [get_ports { ext_btn_tri_i[5] }]; # JA8: 4v
set_property -dict { PACKAGE_PIN A18 IOSTANDARD LVCMOS33 PULLUP true } [get_ports { ext_btn_tri_i[6] }]; # JA9: Mo cua
set_property -dict { PACKAGE_PIN K16 IOSTANDARD LVCMOS33 PULLUP true } [get_ports { ext_btn_tri_i[7] }]; # JA10: Dong nhanh

## LED Matrix 8x8 - 8 chan HANG (R0..R7) tren Pmod JB (qua 8 dien tro 220-330 Ohm)
set_property -dict { PACKAGE_PIN E15 IOSTANDARD LVCMOS33 } [get_ports { mat_row_tri_o[0] }]; # JB1: R0
set_property -dict { PACKAGE_PIN E16 IOSTANDARD LVCMOS33 } [get_ports { mat_row_tri_o[1] }]; # JB2: R1
set_property -dict { PACKAGE_PIN D15 IOSTANDARD LVCMOS33 } [get_ports { mat_row_tri_o[2] }]; # JB3: R2
set_property -dict { PACKAGE_PIN C15 IOSTANDARD LVCMOS33 } [get_ports { mat_row_tri_o[3] }]; # JB4: R3
set_property -dict { PACKAGE_PIN J17 IOSTANDARD LVCMOS33 } [get_ports { mat_row_tri_o[4] }]; # JB7: R4
set_property -dict { PACKAGE_PIN J18 IOSTANDARD LVCMOS33 } [get_ports { mat_row_tri_o[5] }]; # JB8: R5
set_property -dict { PACKAGE_PIN K15 IOSTANDARD LVCMOS33 } [get_ports { mat_row_tri_o[6] }]; # JB9: R6
set_property -dict { PACKAGE_PIN J15 IOSTANDARD LVCMOS33 } [get_ports { mat_row_tri_o[7] }]; # JB10: R7

## LED Matrix 8x8 - 8 chan COT (C0..C7) tren Pmod JC
set_property -dict { PACKAGE_PIN U12 IOSTANDARD LVCMOS33 } [get_ports { mat_col_tri_o[0] }]; # JC1: C0
set_property -dict { PACKAGE_PIN V12 IOSTANDARD LVCMOS33 } [get_ports { mat_col_tri_o[1] }]; # JC2: C1
set_property -dict { PACKAGE_PIN V10 IOSTANDARD LVCMOS33 } [get_ports { mat_col_tri_o[2] }]; # JC3: C2
set_property -dict { PACKAGE_PIN V11 IOSTANDARD LVCMOS33 } [get_ports { mat_col_tri_o[3] }]; # JC4: C3
set_property -dict { PACKAGE_PIN U14 IOSTANDARD LVCMOS33 } [get_ports { mat_col_tri_o[4] }]; # JC7: C4
set_property -dict { PACKAGE_PIN V14 IOSTANDARD LVCMOS33 } [get_ports { mat_col_tri_o[5] }]; # JC8: C5
set_property -dict { PACKAGE_PIN T13 IOSTANDARD LVCMOS33 } [get_ports { mat_col_tri_o[6] }]; # JC9: C6
set_property -dict { PACKAGE_PIN U13 IOSTANDARD LVCMOS33 } [get_ports { mat_col_tri_o[7] }]; # JC10: C7
