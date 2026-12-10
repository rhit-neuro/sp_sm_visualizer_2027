// ap_select_per_slot.v   (DESIGN A: one mux per slot)
// One neuron core. Each of its S synapse slots stores a src_id in
// flip-flops and has its OWN 1-bit N:1 mux:  ap[k] = s_prev[src_id[k]].
// All S APs are valid in cycle 1+PIPE (PIPE = mux pipeline registers, see mux_pipe.v).
//
// src_id loading: a simple shift chain (cfg_en shifts one value in).
//   cfg_in -> src_id[S-1] -> ... -> src_id[0] -> cfg_out (next core)
module ap_select_per_slot #(
    parameter N    = 32,
    parameter S    = 8,
    parameter IDW  = $clog2(N),
    parameter PIPE = 0
)(
    input  wire           clk,
    input  wire           cfg_en,
    input  wire [IDW-1:0] cfg_in,
    output wire [IDW-1:0] cfg_out,
    input  wire [N-1:0]   s_prev,
    output wire [S-1:0]   ap         // ap[k] goes to slot k's h' unit
);
    reg [IDW-1:0] src_id [0:S-1];
    integer k;

    // load the src_id table (only while the core is idle)
    always @(posedge clk) begin
        if (cfg_en) begin
            src_id[S-1] <= cfg_in;
            for (k = 0; k < S-1; k = k + 1) begin
                src_id[k] <= src_id[k+1];
            end
        end
    end
    assign cfg_out = src_id[0];

    // one N:1 mux per slot
    genvar s;
    generate
        for (s = 0; s < S; s = s + 1) begin : slot
            mux_pipe #(.N(N), .IDW(IDW), .PIPE(PIPE)) u_mux (
                .clk(clk), .din(s_prev), .sel(src_id[s]), .dout(ap[s])
            );
        end
    endgenerate
endmodule
