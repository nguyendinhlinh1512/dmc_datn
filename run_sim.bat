@echo off
setlocal
cd /d "%~dp0"
if not exist build mkdir build
set SEL=%1
set RTL=rtl/dmc_encoder.v rtl/syndrome_calc.v rtl/error_locator.v rtl/error_corrector.v rtl/error_report.v rtl/dmc_decoder.v rtl/hamming_secded.v rtl/dmc_mem_ctrl.v rtl/uart_tx.v rtl/uart_report.v rtl/ahb_tester.v rtl/top.v tb/dmc_decoder_top.v

call :run enc      tb_dmc_encoder
call :run dec      tb_dmc_decoder
call :run ham      tb_hamming
call :run uart     tb_uart_tx
call :run ctrl_m0  tb_dmc_mem_ctrl "-Ptb_dmc_mem_ctrl.LOCATOR_MODE=0"
call :run ctrl_m1  tb_dmc_mem_ctrl "-Ptb_dmc_mem_ctrl.LOCATOR_MODE=1"
call :run ctrl_ham tb_dmc_mem_ctrl "-Ptb_dmc_mem_ctrl.ECC_TYPE=1"
call :run ctrl_non tb_dmc_mem_ctrl "-Ptb_dmc_mem_ctrl.ECC_TYPE=2"
call :run top_m0   tb_top "-Ptb_top.LOCATOR_MODE=0"
call :run top_m1   tb_top "-Ptb_top.LOCATOR_MODE=1"
call :run top_ham  tb_top "-Ptb_top.ECC_TYPE=1"
call :run top_non  tb_top "-Ptb_top.ECC_TYPE=2"

echo.
echo ==================== TONG KET ====================
findstr /C:"PASS" /C:"FAIL" build\*.log
endlocal
goto :eof

:run
if "%SEL%"=="" goto run_do
if /i "%SEL%"=="quick" goto run_quick
if /i not "%SEL%"=="%1" goto :eof
goto run_do
:run_quick
if /i "%2"=="tb_top" goto :eof
:run_do
echo.
echo ===== %1 =====
iverilog -g2005 -o build\%1.vvp -s %2 %~3 %IVFLAGS% %RTL% tb/%2.v
if errorlevel 1 goto run_err
vvp -n build\%1.vvp > build\%1.log
type build\%1.log
goto :eof
:run_err
echo %1: FAIL: loi bien dich> build\%1.log
type build\%1.log
goto :eof
