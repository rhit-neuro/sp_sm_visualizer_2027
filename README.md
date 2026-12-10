# sp_sm_visualizer_2027

Visualizers for the Neuroprocessor spike vector and Synaptic Module (ECE460 capstone, KR260).

## Synaptic Module Datapath: Cycle Explorer (`index.html`)

Single-file HTML/JS, no build step: open `index.html` in a browser.

- **Datapath** as a staged architecture diagram (spike in → h′/g′ → g_syn,c → I_syn → I_total → V update → spike out, ionic module feeding I_total, S_next fed back to S_prev). Tokens animate along the wires left to right as each stage finishes; values are live for the selected neuron.
- **Pipeline chart** under the datapath: stages × cycles, with a moving playhead. Click a column to jump to that cycle.
- **Membrane voltage** traces for the 3-neuron demo network.
- Toggle: parallel slot units (17 cycles/step) vs one shared pipelined unit (18 cycles/step).

Model assumptions: block latencies are the (#) labels on the NeuronCore diagram; AP is a one-step impulse (M = 1, no graded synapses); divisions are precomputed; g′ uses the old h and g_syn,c reads the new g′. The ionic module is a stand-in (leak + constant drive).
- **Resource usage** estimator (hand-model estimates, not synthesis): set N neurons and S synapses per neuron to get LUTs, FFs and LUTRAM (distributed RAM) for the spike vector and neuron-core storage. h/g/h′/g′ bit widths are sized from their value range, and the fraction width is checked against the float model. A head-to-head table compares spike delivery and cycles per step with Matt's FIFO + listeners approach.

## Other pages and RTL

- `design_b.html`: an animated explainer of design B (one mux per core). It covers the token walk, the slack timeline, A vs B, and the measured 500 MHz results.
- `scaling.html`: charts of size vs N and S, cycles per step vs spikes K and synapses S, and the clock speed each build reached. Measured Vivado/xsim points are plotted over model lines.
- The spike-delivery RTL is in `rtl/`, the xsim testbench in `sim/`, and the Vivado scripts in `synth/`.
- Results are in `results/results.md` (synthesis) and `results/timing_400_500.md` (400/500 MHz place and route).
