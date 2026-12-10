// mux_pipe.v : 1-bit N:1 mux built as a tree of 4:1 muxes (one LUT6 each),
// with an optional register after each of the first PIPE levels.
//   dout = din[sel], valid PIPE cycles after din and sel.
//
// Level 0 uses sel[1:0] to turn N bits into N/4, level 1 uses sel[3:2], and so on.
// When a level is registered, the select bits that later levels still need
// are registered with it, so the data and its select stay together.
//   PIPE = 0 : no registers (plain N:1 mux, same as before)
//   PIPE = 1 : register after the first 4:1 level (N=32: 32 -> 8 regs -> 8:1)
//   PIPE = 2 : register after the first two levels (N=128: 128 -> 32 -> 8 regs -> 8:1)
module mux_pipe #(
    parameter N    = 32,
    parameter IDW  = $clog2(N),
    parameter PIPE = 0
)(
    input  wire           clk,
    input  wire [N-1:0]   din,
    input  wire [IDW-1:0] sel,
    output wire           dout
);
    localparam LEVELS = (IDW + 1) / 2;     // each level uses 2 select bits
    localparam SW     = 2 * LEVELS;        // select width padded to an even number
    localparam W0     = 1 << SW;           // input width padded to a power of 4

    // lvl holds the data entering each level: level L uses bits [L*W0 +: W0]
    // lsel holds the select entering each level
    wire [W0*(LEVELS+1)-1:0] lvl;
    wire [SW*(LEVELS+1)-1:0] lsel;

    // level 0 input: din padded with zeros, sel padded with zeros
    genvar j, L;
    generate
        for (j = 0; j < W0; j = j + 1) begin : pad_in
            if (j < N) assign lvl[j] = din[j];
            else       assign lvl[j] = 1'b0;
        end
        if (SW > IDW) assign lsel[SW-1:0] = {{(SW-IDW){1'b0}}, sel};
        else          assign lsel[SW-1:0] = sel;

        for (L = 0; L < LEVELS; L = L + 1) begin : level
            // a level with W inputs has W/4 outputs
            localparam WOUT = W0 >> (2 * (L + 1));
            wire [1:0] s = lsel[L*SW + 2*L +: 2];

            for (j = 0; j < W0; j = j + 1) begin : out_bit
                if (j < WOUT) begin : used
                    wire [3:0] four = lvl[L*W0 + 4*j +: 4];
                    wire       m    = four[s];
                    if (L < PIPE) begin : reg_stage
                        reg q;
                        always @(posedge clk) q <= m;
                        assign lvl[(L+1)*W0 + j] = q;
                    end else begin : comb_stage
                        assign lvl[(L+1)*W0 + j] = m;
                    end
                end else begin : unused
                    assign lvl[(L+1)*W0 + j] = 1'b0;
                end
            end

            // carry the select bits to the next level (registered if this level is)
            if (L < PIPE) begin : sel_reg
                reg [SW-1:0] sq;
                always @(posedge clk) sq <= lsel[L*SW +: SW];
                assign lsel[(L+1)*SW +: SW] = sq;
            end else begin : sel_pass
                assign lsel[(L+1)*SW +: SW] = lsel[L*SW +: SW];
            end
        end
    endgenerate

    assign dout = lvl[LEVELS*W0];
endmodule
