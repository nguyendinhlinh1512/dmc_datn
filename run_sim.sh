#!/bin/sh
cd "$(dirname "$0")" || exit 1
mkdir -p build
SEL=$1
RTL="rtl/dmc_encoder.v rtl/syndrome_calc.v rtl/error_locator.v rtl/error_corrector.v rtl/error_report.v rtl/dmc_decoder.v rtl/hamming_secded.v rtl/dmc_mem_ctrl.v rtl/uart_tx.v rtl/uart_report.v rtl/ahb_tester.v rtl/top.v tb/dmc_decoder_top.v"

run() {
    name=$1; top=$2; shift 2
    if [ -n "$SEL" ] && [ "$SEL" != "quick" ] && [ "$SEL" != "$name" ]; then return; fi
    if [ "$SEL" = "quick" ] && [ "$top" = "tb_top" ]; then return; fi
    echo
    echo "===== $name ====="
    if iverilog -g2005 -o "build/$name.vvp" -s "$top" "$@" $IVFLAGS $RTL "tb/$top.v" 2> "build/$name.err"; then
        vvp -n "build/$name.vvp" | tee "build/$name.log"
    else
        cat "build/$name.err"
        echo "$name: FAIL: loi bien dich" | tee "build/$name.log"
    fi
}

run enc      tb_dmc_encoder
run dec      tb_dmc_decoder
run ham      tb_hamming
run uart     tb_uart_tx
run ctrl_m0  tb_dmc_mem_ctrl -Ptb_dmc_mem_ctrl.LOCATOR_MODE=0
run ctrl_m1  tb_dmc_mem_ctrl -Ptb_dmc_mem_ctrl.LOCATOR_MODE=1
run ctrl_ham tb_dmc_mem_ctrl -Ptb_dmc_mem_ctrl.ECC_TYPE=1
run ctrl_non tb_dmc_mem_ctrl -Ptb_dmc_mem_ctrl.ECC_TYPE=2
run top_m0   tb_top -Ptb_top.LOCATOR_MODE=0
run top_m1   tb_top -Ptb_top.LOCATOR_MODE=1
run top_ham  tb_top -Ptb_top.ECC_TYPE=1
run top_non  tb_top -Ptb_top.ECC_TYPE=2

echo
echo "==================== TONG KET ===================="
grep -h -E "PASS|FAIL" build/*.log
