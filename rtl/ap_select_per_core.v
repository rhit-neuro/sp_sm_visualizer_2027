// ap_select_per_core.v   (DESIGN B: one mux per core)
// One neuron core with ONE 1-bit N:1 mux.
// The core's S src_ids sit in a ring of flip-flops. A one-hot token
// walks across the S slots, one slot per cycle:
//   cycle 1+k:  token[k] = 1, ring[0] = src_id[k] goes into the mux
// With PIPE mux registers the answer comes out PIPE cycles later, so
// slot_en is the token delayed by PIPE cycles:
//   cycle 1+k+PIPE:  slot_en[k] = 1, ap = s_prev[src_id[k]]
// slot k's h' unit grabs ap when slot_en[k] is high.
// After S rotations the ring is back in its original order.
//
// src_id loading uses the same ring as a shift chain:
//   cfg_in -> ring[S-1] -> ... -> ring[0] -> cfg_out (next core)
module ap_select_per_core #(
    parameter N    = 32,
    parameter S    = 8,
    parameter IDW  = $clog2(N),
    parameter PIPE = 0
)(
    input  wire           clk,
    input  wire           rst,
    input  wire           step_en,
    input  wire           cfg_en,
    input  wire [IDW-1:0] cfg_in,
    output wire [IDW-1:0] cfg_out,
    input  wire [N-1:0]   s_prev,
    output wire           ap,        // AP for the slot named by slot_en
    output wire [S-1:0]   slot_en    // one-hot: which slot uses ap this cycle
);
    reg [IDW-1:0] ring [0:S-1];
    reg [S-1:0]   token;
    integer k;

    // token: starts at slot 0 the cycle after step_en, shifts left, falls off the end
    always @(posedge clk) begin
        if (rst) begin
            token <= 0;
        end else if (step_en) begin
            token <= 1;
        end else begin
            token <= token << 1;
        end
    end

    // ring: rotate while the token is walking, or shift in new src_ids
    wire rotate = (token != 0);
    always @(posedge clk) begin
        if (cfg_en || rotate) begin
            if (cfg_en)
                ring[S-1] <= cfg_in;
            else
                ring[S-1] <= ring[0];
            for (k = 0; k < S-1; k = k + 1) begin
                ring[k] <= ring[k+1];
            end
        end
    end
    assign cfg_out = ring[0];

    // the one mux for this core
    mux_pipe #(.N(N), .IDW(IDW), .PIPE(PIPE)) u_mux (
        .clk(clk), .din(s_prev), .sel(ring[0]), .dout(ap)
    );

    // delay the token by PIPE cycles so slot_en lines up with ap
    generate
        if (PIPE == 0) begin : no_delay
            assign slot_en = token;
        end else begin : delay
            reg [S-1:0] tq [0:PIPE-1];
            integer p;
            always @(posedge clk) begin
                if (rst) begin
                    for (p = 0; p < PIPE; p = p + 1) tq[p] <= 0;
                end else begin
                    tq[0] <= token;
                    for (p = 1; p < PIPE; p = p + 1) tq[p] <= tq[p-1];
                end
            end
            assign slot_en = tq[PIPE-1];
        end
    endgenerate
endmodule
