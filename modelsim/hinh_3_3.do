do modelsim/compile.do
vsim -voptargs=+acc -onfinish stop work.tb_dmc_encoder
configure wave -signalnamewidth 1 -namecolwidth 120 -valuecolwidth 90 -timelineunits ns
add wave -divider "INPUT"
add wave -radix hex sim:/tb_dmc_encoder/d_wr
add wave -radix hex sim:/tb_dmc_encoder/d_rd
add wave            sim:/tb_dmc_encoder/en
add wave -divider "OUTPUT"
add wave -radix hex sim:/tb_dmc_encoder/h sim:/tb_dmc_encoder/v
run -all
wave zoom range 0ns 4ns
