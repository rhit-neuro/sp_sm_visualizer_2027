// delivery_a.v : spike vector + design A for N cores (synthesis top for A).
// Outputs every slot's AP so synthesis keeps all the muxes.
module delivery_a #(
    parameter N   = 32,
    parameter S   = 8,
    parameter IDW  = $clog2(N),
    parameter PIPE = 0          // mux pipeline registers (see mux_pipe.v)
)(
    input  wire           clk,
    input  wire           rst,
    input  wire           step_en,
    input  wire           cmp_en,
    input  wire [N-1:0]   spike_in,
    input  wire           cfg_en,
    input  wire [IDW-1:0] cfg_in,
    output wire [IDW-1:0] cfg_out,
    output wire [N*S-1:0] ap          // ap[i*S+k] = core i, slot k
);
    wire [N-1:0]   s_prev;
    wire [IDW-1:0] chain [0:N];

    spike_vector #(.N(N)) u_sv (
        .clk(clk), .rst(rst), .step_en(step_en), .cmp_en(cmp_en),
        .spike_in(spike_in), .s_prev(s_prev)
    );

    assign chain[0] = cfg_in;
    genvar i;
    generate
        for (i = 0; i < N; i = i + 1) begin : core
            ap_select_per_slot #(.N(N), .S(S), .IDW(IDW), .PIPE(PIPE)) u_sel (
                .clk(clk), .cfg_en(cfg_en),
                .cfg_in(chain[i]), .cfg_out(chain[i+1]),
                .s_prev(s_prev), .ap(ap[i*S +: S])
            );
        end
    endgenerate
    assign cfg_out = chain[N];
endmodule
