do modelsim/compile.do
file delete -force fig_t35.txt
vsim -voptargs=+acc -onfinish stop -gLOCATOR_MODE=1 -gTRIALS=20 work.tb_dmc_mem_ctrl +FIGTIME
configure wave -signalnamewidth 1 -namecolwidth 120 -valuecolwidth 90 -timelineunits ns
add wave            sim:/tb_dmc_mem_ctrl/clk
add wave -divider "AHB-LITE BUS"
add wave -radix hex sim:/tb_dmc_mem_ctrl/HADDR
add wave            sim:/tb_dmc_mem_ctrl/HTRANS sim:/tb_dmc_mem_ctrl/HWRITE
add wave -radix hex sim:/tb_dmc_mem_ctrl/HRDATA
add wave            sim:/tb_dmc_mem_ctrl/HREADYOUT sim:/tb_dmc_mem_ctrl/HRESP
add wave -divider "CONTROLLER"
add wave -radix unsigned sim:/tb_dmc_mem_ctrl/dut/ph
add wave            sim:/tb_dmc_mem_ctrl/dut/syn0 sim:/tb_dmc_mem_ctrl/dut/dec_err sim:/tb_dmc_mem_ctrl/dut/dec_unc
add wave            sim:/tb_dmc_mem_ctrl/dut/last_err sim:/tb_dmc_mem_ctrl/dut/last_unc sim:/tb_dmc_mem_ctrl/dut/we
run -all
set fh [open fig_t35.txt r]; set t0 [string trim [gets $fh]]; close $fh
wave zoom range ${t0}ns [expr {$t0 + 70}]ns
