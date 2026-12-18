set quick 0
if {[info exists argc] && $argc > 0 && $1 eq "quick"} { set quick 1 }
do modelsim/compile.do
set results {}

proc run_tb {name top args} {
    global results
    echo ""
    echo "===== $name ====="
    eval vsim -quiet -voptargs=+acc -onfinish stop $args work.$top
    run -all
    if {[catch {set e [examine -radix decimal sim:/$top/errors]}]} {
        set v "$name: KHONG DOC DUOC KET QUA (xem transcript)"
    } elseif {$e == 0} {
        set v "$name: PASS"
    } else {
        set v "$name: FAIL ($e loi)"
    }
    lappend results $v
    quit -sim
}

run_tb enc      tb_dmc_encoder
run_tb dec      tb_dmc_decoder
run_tb uart     tb_uart_tx
run_tb ham      tb_hamming
run_tb ctrl_m0  tb_dmc_mem_ctrl -gLOCATOR_MODE=0
run_tb ctrl_m1  tb_dmc_mem_ctrl -gLOCATOR_MODE=1
run_tb ctrl_ham tb_dmc_mem_ctrl -gECC_TYPE=1
run_tb ctrl_non tb_dmc_mem_ctrl -gECC_TYPE=2
run_tb ctrl_m0_l16  tb_dmc_mem_ctrl -gLOCATOR_MODE=0 -gL_MAX=16
run_tb ctrl_m1_l16  tb_dmc_mem_ctrl -gLOCATOR_MODE=1 -gL_MAX=16
run_tb ctrl_ham_l16 tb_dmc_mem_ctrl -gECC_TYPE=1 -gL_MAX=16
if {!$quick} {
    run_tb top_m0  tb_top -gLOCATOR_MODE=0
    run_tb top_m1  tb_top -gLOCATOR_MODE=1
    run_tb top_ham tb_top -gECC_TYPE=1
    run_tb top_non tb_top -gECC_TYPE=2
}

echo ""
echo "==================== TONG KET ===================="
foreach r $results { echo $r }
