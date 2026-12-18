do modelsim/compile.do
vsim -voptargs=+acc -onfinish stop work.tb_uart_tx
configure wave -signalnamewidth 1 -namecolwidth 120 -valuecolwidth 90 -timelineunits us
add wave            sim:/tb_uart_tx/tx_start
add wave -radix hex sim:/tb_uart_tx/tx_data
add wave            sim:/tb_uart_tx/tx_busy
add wave            sim:/tb_uart_tx/tx
run -all
wave zoom range 0us 100us
