`timescale 1ns / 1ps
// tb_spike_delivery.v
// Runs step_top for design A (DESIGN=0) or B (DESIGN=1) and:
//   1. loads a random src_id table through the cfg shift chain
//   2. runs 2*(N+1) steps; step t fires K = t mod (N+1) random neurons,
//      so every K from 0 to N is delivered twice
//   3. checks every slot's AP against the reference S_prev[src_id]
//   4. counts cycles: step_en (c0) -> last h' cycle, and step_en -> next step_en
// Prints one RESULT line per step and a SUMMARY line at the end.
module tb_spike_delivery;
    parameter DESIGN = 0;
    parameter N      = 32;
    parameter S      = 8;
    parameter SEED   = 1;
    parameter PIPE   = 0;          // mux pipeline registers
    localparam HLAT   = 3;          // h' unit latency (fully registered DSP48E2)
    localparam IDW    = $clog2(N);
    localparam LEV    = $clog2(9 + S);
    localparam NSTEPS = 2 * (N + 1);

    // expected numbers from the visualizer's schedule()
    localparam V_END   = 8 + LEV + 4 - 1;                 // last V-update cycle
    localparam H_END   = (DESIGN == 0) ? (PIPE + HLAT) : (S - 1 + PIPE + HLAT);   // last h' cycle
    localparam M1      = (V_END > H_END) ? V_END : H_END;
    localparam M2      = (M1 > 8) ? M1 : 8;
    localparam L_EXP   = M2 + 2;                          // cycles per step

    reg clk = 0;
    always #5 clk = ~clk;

    reg            rst = 1;
    reg            run = 0;
    reg  [N-1:0]   spike_in = 0;
    reg            cfg_en = 0;
    reg  [IDW-1:0] cfg_in = 0;
    wire           step_en, cmp_en, h_all_done;
    wire [N*S-1:0] ap_seen;

    step_top #(.DESIGN(DESIGN), .N(N), .S(S), .PIPE(PIPE)) dut (
        .clk(clk), .rst(rst), .run(run), .spike_in(spike_in),
        .cfg_en(cfg_en), .cfg_in(cfg_in),
        .a_r(16'd49152),      // 0.75 = 1 - dt/tau_rise
        .k_h(15'd6144),       // 0.75 = dt*h0/tau_rise  (2.13 format)
        .step_en(step_en), .cmp_en(cmp_en), .h_all_done(h_all_done),
        .ap_seen(ap_seen)
    );

    // reference model
    reg [IDW-1:0] src [0:N*S-1];      // src[i*S+k] = core i, slot k
    reg [N-1:0]   exp_sprev;          // what S_prev should be this step
    reg [N-1:0]   last_pattern;       // spikes written during the previous step
    reg [N-1:0]   pat;
    integer i, k, idx, cnt, seed;
    integer step, cyc, h_last, period, kdel, errors, h_seen;
    integer pmin, pmax, hmin, hmax;
    integer h_errors = 0;

    // ---- pick K distinct random neurons ----
    task make_pattern;
        input integer kk;
        begin
            pat = 0;
            cnt = 0;
            while (cnt < kk) begin
                idx = $unsigned($random(seed)) % N;
                if (pat[idx] == 0) begin
                    pat[idx] = 1;
                    cnt = cnt + 1;
                end
            end
        end
    endtask

    initial begin
        seed   = SEED;
        errors = 0;
        pmin = 1000; pmax = 0; hmin = 1000; hmax = 0;

        // random src_id table
        for (i = 0; i < N*S; i = i + 1)
            src[i] = $unsigned($random(seed)) % N;

        repeat (3) @(negedge clk);
        rst = 0;

        // shift the table in: core N-1 first, slot 0 first (see ap_select_* comments)
        for (i = N-1; i >= 0; i = i - 1) begin
            for (k = 0; k < S; k = k + 1) begin
                @(negedge clk);
                cfg_en = 1;
                cfg_in = src[i*S + k];
            end
        end
        @(negedge clk);
        cfg_en = 0;

        $display("DESIGN=%s N=%0d S=%0d PIPE=%0d LEV=%0d expected: h' last cycle c%0d, %0d cycles/step",
                 (DESIGN == 0) ? "A" : "B", N, S, PIPE, LEV, H_END, L_EXP);

        run          = 1;
        step         = -1;
        cyc          = 0;
        last_pattern = 0;
        h_seen       = 0;
        h_last       = -1;

        // everything below samples on the falling edge, when signals are settled
        while (step < NSTEPS) begin
            @(negedge clk);
            if (step_en) begin
                if (step >= 0) begin
                    period = cyc + 1;
                    $display("RESULT design=%s N=%0d S=%0d step=%0d K=%0d h_last=c%0d cycles=%0d",
                             (DESIGN == 0) ? "A" : "B", N, S, step, kdel, h_last, period);
                    if (period < pmin) pmin = period;
                    if (period > pmax) pmax = period;
                    if (h_last < hmin) hmin = h_last;
                    if (h_last > hmax) hmax = h_last;
                    if (period != L_EXP || h_last != H_END) begin
                        $display("ERROR: cycle count differs from the schedule() model");
                        errors = errors + 1;
                    end
                end
                step   = step + 1;
                cyc    = 0;
                h_seen = 0;
                h_last = -1;
                // S_prev for this step = spikes written in the previous step
                exp_sprev = last_pattern;
                kdel = 0;
                for (i = 0; i < N; i = i + 1)
                    kdel = kdel + exp_sprev[i];
                // new spikes for this step (captured at compare, delivered next step)
                make_pattern(step % (N + 1));
                spike_in     = pat;
                last_pattern = pat;
            end else begin
                cyc = cyc + 1;
            end

            // first cycle where every real h' done flag is set -> last h' cycle was the one before
            if (!step_en && cyc >= 1 && (&dut.hp_done) && !h_seen) begin
                h_seen = 1;
                h_last = cyc - 1;
            end

            // at compare, every slot's AP must equal S_prev[src_id]
            if (cmp_en && step >= 0) begin
                // the controller's fixed schedule must not compare before every h' is really done
                if ((&dut.hp_done) !== 1'b1) begin
                    $display("ERROR: step %0d: compare happened before every h' unit finished", step);
                    errors = errors + 1;
                end
                for (i = 0; i < N*S; i = i + 1) begin
                    if (ap_seen[i] !== exp_sprev[src[i]]) begin
                        if (errors < 10)
                            $display("ERROR: step %0d core %0d slot %0d src %0d: ap=%b expected %b",
                                     step, i / S, i % S, src[i], ap_seen[i], exp_sprev[src[i]]);
                        errors = errors + 1;
                    end
                end
            end
        end

        errors = errors + h_errors;
        $display("h' value checks: %0d mismatches against the reference h' = (a_r*h >> 16) + (AP ? k_h : 0)", h_errors);
        $display("SUMMARY design=%s N=%0d S=%0d PIPE=%0d steps=%0d K=0..%0d h_last=c%0d..c%0d cycles/step=%0d..%0d expected=%0d errors=%0d %s",
                 (DESIGN == 0) ? "A" : "B", N, S, PIPE, NSTEPS, N, hmin, hmax, pmin, pmax, L_EXP, errors,
                 (errors == 0) ? "PASS" : "FAIL");
        $finish;
    end

    // ---- per-slot h' value check ----
    // Each slot keeps its own reference h. At every compare the DUT's h (the DSP's
    // P register) must equal  (a_r*h_ref >> 16) + (AP ? k_h : 0)  with a_r = 0.75, k_h = 0.75.

    genvar g;
    generate
        for (g = 0; g < N*S; g = g + 1) begin : hchk
            reg [14:0] h_ref = 0;
            reg [30:0] prod;
            always @(negedge clk) begin
                if (cmp_en && step >= 0) begin
                    prod = h_ref * 16'd49152;
                    if (exp_sprev[src[g]])
                        h_ref = prod[30:16] + 15'd6144;
                    else
                        h_ref = prod[30:16];
                    if (dut.hp[g].h_val !== h_ref) begin
                        if (h_errors < 5)
                            $display("ERROR: step %0d slot %0d: h=%0d expected %0d", step, g, dut.hp[g].h_val, h_ref);
                        h_errors = h_errors + 1;
                    end
                end
            end
        end
    endgenerate

    initial begin
        #2000000;
        $display("TIMEOUT");
        $finish;
    end
endmodule
