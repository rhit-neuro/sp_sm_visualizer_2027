// step_top.v : one time step of N neuron cores, for counting cycles.
//   DESIGN = 0 -> design A (one mux per slot)
//   DESIGN = 1 -> design B (one mux per core)
// Real parts : spike vector, AP select, N*S h' units.
// Stubs      : g', g_syn,c, I_syn, ionic, ionic update, I_total adder tree,
//              V update. Each stub is just a delay line with the latency
//              from the NeuronCore diagram.
// A "<name>_rdy" pulse is high in the first cycle the block's result can be used.
//   c0       step_en (swap S_prev/S_next)
//   c1-2     h', g'           c3-5  g_syn,c      c6  I_syn
//   c1-7     ionic module     c1-8  ionic update
//   I_total starts when I_syn and ionic are both done, LEV levels
//   V update 4 cycles, then compare (+ commit) once V, all h' and ionic update are done.
// h' timing (2026-12-09): the mux has PIPE pipeline registers and the h' unit takes
// HLAT = 3 cycles (fully registered DSP48E2), so
//   A: every slot starts h' in cycle 1+PIPE, last h' cycle = PIPE + HLAT
//   B: slot k starts in cycle 1+k+PIPE,     last h' cycle = S - 1 + PIPE + HLAT
// The controller uses that fixed schedule (like a real sequencer would) instead of
// AND-ing all N*S done flags, which would be a 256..1024-input AND in one cycle.
// The testbench reads the real done flags (hp_done) and checks they are all set
// by the time compare happens.
module step_top #(
    parameter DESIGN = 0,
    parameter N      = 32,
    parameter S      = 8,
    parameter IDW    = $clog2(N),
    parameter LEV    = $clog2(9 + S),  // adder tree levels for 9+S inputs
    parameter PIPE   = 0                // mux pipeline registers (see mux_pipe.v)
)(
    input  wire           clk,
    input  wire           rst,
    input  wire           run,
    input  wire [N-1:0]   spike_in,
    input  wire           cfg_en,
    input  wire [IDW-1:0] cfg_in,
    input  wire [15:0]    a_r,
    input  wire [14:0]    k_h,
    output reg            step_en,
    output wire           cmp_en,
    output wire           h_all_done,
    output wire [N*S-1:0] ap_seen
);
    // ---------------- step controller ----------------
    reg busy;
    always @(posedge clk) begin
        if (rst) begin
            step_en <= 0;
            busy    <= 0;
        end else begin
            step_en <= 0;
            if (step_en) busy <= 1;
            if (cmp_en)  busy <= 0;
            if (run && !busy && !step_en) step_en <= 1;   // first step
            if (run && cmp_en)            step_en <= 1;   // next step right after compare
        end
    end

    // ---------------- stub blocks (delay lines) ----------------
    wire c1;          // pulse in cycle 1
    wire gp_rdy, gc_rdy, is_rdy, ion_rdy, ionu_rdy, sum_rdy, v_rdy;
    delay_line #(.LAT(1)) d_c1   (.clk(clk), .rst(rst), .in(step_en), .out(c1));
    delay_line #(.LAT(2)) d_gp   (.clk(clk), .rst(rst), .in(c1),      .out(gp_rdy));
    delay_line #(.LAT(3)) d_gc   (.clk(clk), .rst(rst), .in(gp_rdy),  .out(gc_rdy));
    delay_line #(.LAT(1)) d_is   (.clk(clk), .rst(rst), .in(gc_rdy),  .out(is_rdy));
    delay_line #(.LAT(7)) d_ion  (.clk(clk), .rst(rst), .in(c1),      .out(ion_rdy));
    delay_line #(.LAT(8)) d_ionu (.clk(clk), .rst(rst), .in(c1),      .out(ionu_rdy));

    // I_total waits for both I_syn and the ionic module
    reg is_f, ion_f, sum_started;
    wire is_ok  = is_f  | is_rdy;
    wire ion_ok = ion_f | ion_rdy;
    wire sum_go = is_ok & ion_ok & !sum_started & busy;
    always @(posedge clk) begin
        if (rst || step_en) begin
            is_f <= 0; ion_f <= 0; sum_started <= 0;
        end else begin
            if (is_rdy)  is_f  <= 1;
            if (ion_rdy) ion_f <= 1;
            if (sum_go)  sum_started <= 1;
        end
    end
    delay_line #(.LAT(LEV)) d_sum (.clk(clk), .rst(rst), .in(sum_go),  .out(sum_rdy));
    delay_line #(.LAT(4))   d_v   (.clk(clk), .rst(rst), .in(sum_rdy), .out(v_rdy));


    // ---------------- h' schedule ----------------
    localparam HLAT  = 3;                                   // h' unit latency
    localparam H_END = (DESIGN == 0) ? (PIPE + HLAT)        // last h' cycle
                                     : (S - 1 + PIPE + HLAT);
    wire h_rdy;     // pulse in cycle H_END+1
    delay_line #(.LAT(H_END)) d_h (.clk(clk), .rst(rst), .in(c1), .out(h_rdy));

    // compare waits for V, the ionic update and every h'
    reg v_f, ionu_f, h_f;
    always @(posedge clk) begin
        if (rst || step_en) begin
            v_f <= 0; ionu_f <= 0; h_f <= 0;
        end else begin
            if (v_rdy)    v_f    <= 1;
            if (ionu_rdy) ionu_f <= 1;
            if (h_rdy)    h_f    <= 1;
        end
    end
    assign h_all_done = h_f | h_rdy;
    assign cmp_en = busy & !step_en & (v_f | v_rdy) & (ionu_f | ionu_rdy) & h_all_done;

    // ---------------- spike delivery + h' units ----------------
    wire [N*S-1:0] hp_start;
    wire [N*S-1:0] hp_ap;
    wire [N*S-1:0] hp_done;    // not used by the hardware; the testbench reads it
    wire [IDW-1:0] cfg_out;

    generate
        if (DESIGN == 0) begin : des_a
            wire [N*S-1:0] ap;
            wire           a_start;     // cycle 1+PIPE
            delivery_a #(.N(N), .S(S), .IDW(IDW), .PIPE(PIPE)) u_del (
                .clk(clk), .rst(rst), .step_en(step_en), .cmp_en(cmp_en),
                .spike_in(spike_in), .cfg_en(cfg_en), .cfg_in(cfg_in),
                .cfg_out(cfg_out), .ap(ap)
            );
            if (PIPE == 0) begin : no_dly
                assign a_start = c1;
            end else begin : dly
                delay_line #(.LAT(PIPE)) d_a (.clk(clk), .rst(rst), .in(c1), .out(a_start));
            end
            assign hp_ap    = ap;
            assign hp_start = {(N*S){a_start}};   // every slot starts in cycle 1+PIPE
        end else begin : des_b
            wire [N-1:0]   ap;
            wire [N*S-1:0] slot_en;
            delivery_b #(.N(N), .S(S), .IDW(IDW), .PIPE(PIPE)) u_del (
                .clk(clk), .rst(rst), .step_en(step_en), .cmp_en(cmp_en),
                .spike_in(spike_in), .cfg_en(cfg_en), .cfg_in(cfg_in),
                .cfg_out(cfg_out), .ap(ap), .slot_en(slot_en)
            );
            genvar ci, si;
            for (ci = 0; ci < N; ci = ci + 1) begin : core
                for (si = 0; si < S; si = si + 1) begin : slot
                    assign hp_ap[ci*S + si] = ap[ci];   // one mux shared by the core's slots
                end
            end
            assign hp_start = slot_en;               // slot k starts in cycle 1+k+PIPE
        end
    endgenerate

    // DONT_TOUCH: nothing outside reads h, so without it Vivado deletes the
    // multiplier (that happened in the 2026-12-08 timing run).
    genvar j;
    generate
        for (j = 0; j < N*S; j = j + 1) begin : hp
            wire [14:0] h_val;
            (* DONT_TOUCH = "TRUE" *)
            hprime_unit u_hp (
                .clk(clk), .rst(rst), .step_en(step_en),
                .start(hp_start[j]), .ap(hp_ap[j]),
                .a_r(a_r), .k_h(k_h),
                .h(h_val), .done_flag(hp_done[j]), .ap_seen(ap_seen[j])
            );
        end
    endgenerate
endmodule
