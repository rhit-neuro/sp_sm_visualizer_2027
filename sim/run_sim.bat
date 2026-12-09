@echo off
rem run_sim.bat DESIGN N S
rem   DESIGN 0 = A (one mux per slot), 1 = B (one mux per core)
rem Builds in C:\Users\Public\spike_delivery_build\sim (Vivado is slow on the network share).
rem Example:  run_sim.bat 1 32 8
setlocal
set VIV=C:\AMDDesignTools\2026.1\Vivado\bin
set SRC=%~dp0..\rtl\
set TB=%~dp0
set WORK=C:\Users\Public\spike_delivery_build\sim
if not exist %WORK% mkdir %WORK%
pushd %WORK%
call %VIV%\xvlog.bat %SRC%spike_vector.v %SRC%ap_select_per_slot.v %SRC%ap_select_per_core.v %SRC%delivery_a.v %SRC%delivery_b.v %SRC%hprime_unit.v %SRC%delay_line.v %SRC%step_top.v %TB%tb_spike_delivery.v > nul
call %VIV%\xelab.bat tb_spike_delivery -generic_top "DESIGN=%1" -generic_top "N=%2" -generic_top "S=%3" -s snap_%1_%2_%3 > nul
call %VIV%\xsim.bat snap_%1_%2_%3 -R -log sim_%1_%2_%3.log > nul
findstr /b "DESIGN RESULT SUMMARY ERROR TIMEOUT" sim_%1_%2_%3.log
popd
