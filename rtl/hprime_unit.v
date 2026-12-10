// hprime_unit.v : one synapse slot's h' unit, unsigned fixed point.
//   h' = a_r * h + (ap ? k_h : 0)
//   h and k_h are 2.13 (15 bits), a_r is 0.16 (16 bits).
//
// Written so Vivado maps it onto ONE DSP48E2 with every register used
// (DS925: a DSP48E2 only reaches its top speed with all its pipeline registers).
//   cycle 1 (start) : A/B input registers  <- a_r, h ;  ap saved
//   cycle 2         : M register <- a_r * h ;  C register <- (ap ? k_h : 0) << 16
//   cycle 3         : P register <- M + C          (P holds h', which becomes h)
// So h' takes HLAT = 3 cycles (it was 2 before 2026-12-09).
// The k_h term is shifted left 16 so it lines up with the product's binary point;
// that gives exactly the same answer as (a_r*h >> 16) + k_h.
// done_flag goes high after cycle 3 and stays high until the next step_en.
// ap_seen keeps the AP this slot used, so the testbench can check it.
module hprime_unit (
    input  wire        clk,
    input  wire        rst,
    input  wire        step_en,
    input  wire        start,
    input  wire        ap,
    input  wire [15:0] a_r,
    input  wire [14:0] k_h,
    output wire [14:0] h,
    output reg         done_flag,
    output wire        ap_seen
);
    // stage 1 registers (DSP A, B inputs)
    reg [15:0] a_q;
    reg [14:0] h_q;
    reg        ap_q;
    // stage 2 registers (DSP M and C)
    (* use_dsp = "yes" *) reg [30:0] m;
    reg [30:0] c_q;
    // stage 3 register (DSP P)
    reg [30:0] p;
    // which stage is busy
    reg v1, v2;

    always @(posedge clk) begin
        if (rst) begin
            a_q <= 0; h_q <= 0; ap_q <= 0;
            m   <= 0; c_q <= 0;
            p   <= 0;
            v1  <= 0; v2  <= 0;
            done_flag <= 0;
        end else begin
            v1 <= start;
            v2 <= v1;
            if (step_en) begin
                done_flag <= 0;
            end
            // cycle 1
            if (start) begin
                a_q  <= a_r;
                h_q  <= h;
                ap_q <= ap;
            end
            // cycle 2
            if (v1) begin
                m <= a_q * h_q;
                if (ap_q)
                    c_q <= {k_h, 16'b0};
                else
                    c_q <= 0;
            end
            // cycle 3
            if (v2) begin
                p         <= m + c_q;
                done_flag <= 1;
            end
        end
    end

    assign h       = p[30:16];
    assign ap_seen = ap_q;
endmodule
