do modelsim/compile.do
vsim -voptargs=+acc -onfinish stop work.tb_dmc_decoder
configure wave -signalnamewidth 1 -namecolwidth 120 -valuecolwidth 90 -timelineunits ns
add wave -divider "CODEWORD READ"
add wave -radix hex sim:/tb_dmc_decoder/d_in
add wave -radix hex sim:/tb_dmc_decoder/h_in
add wave -radix hex sim:/tb_dmc_decoder/v_in
add wave -divider "MODE 0"
add wave -radix hex sim:/tb_dmc_decoder/d_out0
add wave            sim:/tb_dmc_decoder/err0 sim:/tb_dmc_decoder/unc0
add wave -divider "MODE 1"
add wave -radix hex sim:/tb_dmc_decoder/d_out1
add wave            sim:/tb_dmc_decoder/err1 sim:/tb_dmc_decoder/unc1
run -all
wave zoom range 0ns 7ns
