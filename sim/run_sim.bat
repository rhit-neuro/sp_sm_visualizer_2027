@echo off
rem run_sim.bat DESIGN N S [PIPE]
rem   DESIGN 0 = A (one mux per slot), 1 = B (one mux per core)
rem Builds in C:\Users\Public\spike_delivery_build\sim (Vivado is slow on the network share).
rem   PIPE = mux pipeline registers (default 0)
rem Example:  run_sim.bat 1 32 8 1
setlocal
set VIV=C:\AMDDesignTools\2026.1\Vivado\bin
set SRC=%~dp0..\rtl\
set TB=%~dp0
set P=%4
if "%P%"=="" set P=0
set WORK=C:\Users\Public\spike_delivery_build\sim
if not exist %WORK% mkdir %WORK%
pushd %WORK%
call %VIV%\xvlog.bat %SRC%spike_vector.v %SRC%mux_pipe.v %SRC%ap_select_per_slot.v %SRC%ap_select_per_core.v %SRC%delivery_a.v %SRC%delivery_b.v %SRC%hprime_unit.v %SRC%delay_line.v %SRC%step_top.v %TB%tb_spike_delivery.v > nul
call %VIV%\xelab.bat tb_spike_delivery -generic_top "DESIGN=%1" -generic_top "N=%2" -generic_top "S=%3" -generic_top "PIPE=%P%" -s snap_%1_%2_%3_%P% > nul
call %VIV%\xsim.bat snap_%1_%2_%3_%P% -R -log sim_%1_%2_%3_%P%.log > nul
findstr /b "DESIGN RESULT SUMMARY ERROR TIMEOUT h'" sim_%1_%2_%3_%P%.log
popd
