# Spike delivery: Vivado results vs the visualizer's estimates

Run 2026-12-08, Vivado 2026.1, part `xck26-sfvc784-2LV-c` (KR260 K26 SOM), out-of-context synthesis.
"Estimate" = the page's `renderRes()` hand model. "Synth" = Vivado `synth_design` utilization report (measured).
Reports are in `reports/`.

## What was built

| File | What it is |
|---|---|
| `rtl/spike_vector.v` | S_prev / S_next, N bits each. Swap on `step_en`; neurons OR their bit into S_next on `cmp_en`. |
| `rtl/ap_select_per_slot.v` | Design A, one core: S src_id registers, one 1-bit N:1 mux per slot. |
| `rtl/ap_select_per_core.v` | Design B, one core: S-entry src_id ring, one-hot slot token, ONE N:1 mux. |
| `rtl/delivery_a.v`, `rtl/delivery_b.v` | Synthesis tops: spike vector + N cores. |
| `rtl/hprime_unit.v` | 2-cycle fixed-point h′ = a_r·h + (AP ? k_h : 0), one per slot. |
| `rtl/delay_line.v`, `rtl/step_top.v` | Step model: real delivery + h′ units; g′, g_syn,c, I_syn, ionic, I_total, V are delay-line stubs with the diagram latencies. |
| `sim/tb_spike_delivery.v`, `sim/run_sim.bat` | xsim testbench (`run_sim.bat <0=A|1=B> <N> <S>`). |
| `synth/synth.tcl` | OOC synthesis / timing script. |

src_id tables are loaded through a shift chain (`cfg_en`, `cfg_in`) that runs through all cores. In A this costs no LUTs, because a register with clock enable is free. In B the ring needs a 2:1 mux on its input (load vs rotate), which costs N·IDW LUTs. Neither estimate counts config loading.

## Cycles per step (xsim, measured)

The testbench ran 66 steps per run, with K = 0…N spikes delivered (each K twice). It checked every slot's AP against S_prev[src_id], and every run had 0 errors.

| N, S | Design | Last h′ cycle | Cycles / step (sim) | `schedule()` estimate |
|---|---|---|---|---|
| 32, 2 | A | c2 | 17 at every K | 17 |
| 32, 2 | B | c3 | 17 at every K | 17 |
| 32, 8 | A | c2 | **18** at every K | 18 |
| 32, 8 | B | c9 | **18** at every K | 18 |
| 32, 16 | A | c2 | 18 at every K | 18 |
| 32, 16 | B | c17 | 19 at every K | 19 |

Cycle counts don't depend on K for either design. B's token walk hides behind the I_syn → I_total → V path. By the schedule model it stays hidden while S + 1 ≤ 16, so up to S = 15 (only S ≤ 8 was simulated). At S = 16 it adds one cycle (simulated).

## Resources at N = 32, S = 8 (spike delivery only: spike vector + AP select + src_id storage)

### Design A: one mux per slot

| | LUTs | LUT as memory | FFs | F7 mux | BRAM / DSP |
|---|---|---|---|---|---|
| Estimate | 2,080 | 0 | 1,344 | – | 0 / 0 |
| **Synth** | **2,337** | 0 | **1,344** | 1,024 | 0 / 0 |

- FFs match exactly: 64 for the spike vector plus 256 × 5 b of src_id.
- LUTs are 12% over the estimate. Each 32:1 mux came out as 8 LUT6 + 4 MUXF7 + 1 extra LUT6 (9 LUTs, not ⌈N/4⌉ = 8). Vivado didn't use the F8/F9 muxes. 256 × 9 = 2,304, plus 33 LUTs for the spike vector, gives 2,337.

### Design B: one mux per core

| | LUTs | of which SRL (shift reg) | LUTRAM | FFs | F7 mux | BRAM / DSP |
|---|---|---|---|---|---|---|
| Estimate | 288 | – | 0 | 1,600 | – | 0 / 0 |
| **Synth, Vivado defaults** | **579** | 160 | 0 | **232** | 128 | 0 / 0 |
| **Synth, registers forced to FFs** (`-shreg_min_size 1000 -keep_equivalent_registers`) | **480** | 0 | 0 | **1,600** | 128 | 0 / 0 |

- With registers forced to FFs, the FF count matches the estimate exactly: 64 + 1,280 ring + 256 token.
  LUTs are 480 = 288 for the muxes (9 per core, as in A) + 32 for the spike vector + 160 for the ring load/rotate mux, which the estimate doesn't count.
- With Vivado's defaults, two optimizations kick in:
  1. **The src_id ring becomes SRL16E shift registers.** Each 8-deep bit is 1 SRL + 1 output FF, so 1,280 FFs turn into 160 SRL LUTs + 160 FFs. The report lists them under "LUT as Memory", but they are shift registers, not distributed RAM. LUTRAM bits = 0.
  2. **The 32 identical slot tokens merge into one** 8-FF token, because every core's token holds the same value.
  So B by default: **579 LUT, 232 FF.** That's about 4× fewer LUTs and 6× fewer FFs than A.

### Summary at N = 32, S = 8

| Design | Cycles/step | LUTs (est → synth) | FFs (est → synth) | LUTRAM |
|---|---|---|---|---|
| A: one mux per slot | 18 → 18 | 2,080 → 2,337 | 1,344 → 1,344 | 0 |
| B: one mux per core (defaults) | 18 → 18 | 288 → 579 (160 are SRLs) | 1,600 → 232 | 0 |
| B: one mux per core (all FFs) | 18 → 18 | 288 → 480 | 1,600 → 1,600 | 0 |
| Matt (his table, NOT synthesised here) | max(18, K+5) | ≈708 | ≈2,100 | 192 b |

## Timing at 300 MHz (step_top, synth + opt + place + route, OOC)

| Design | WNS | Critical path |
|---|---|---|
| A | **+0.546 ns** (met) | s_prev → 32:1 mux (LUT6, MUXF7, LUT6) → slot's AP capture register, 2.78 ns |
| B | **+0.807 ns** (met) | same kind of path, 2.52 ns |

Both N:1 muxes close at 300 MHz at N = 32, and the path is 84% routing.
Caveat: the h′ multiplier was removed in these runs (Vivado: "Removed DSP48E2 … in constant propagation"), because h isn't an output of `step_top` and nothing downstream reads it. So the path ends at the h′ unit's AP capture register, which is exactly the mux path we wanted to time, but the h′ arithmetic itself wasn't timed.

## Not done yet

- N ∈ {16, 64, 128} × S ∈ {2, 4, 16} sweep (synth.tcl supports it: `-tclargs util <top> <N> <S>`).
- Design 4 (shared unit) and Matt's design (need his RTL).
- Page estimator not updated.
