// fp_mac_wrap.v : timing wrapper for the team's FP32 multiply-add
// (Caravel_Kria rtl/sigmoid_lut/LUT_MAC_Module.v, used twice by SM_h_accumulator).
// LUT_MAC_Module is fully combinational, so it is put between an input
// register and an output register. The register-to-register path is the
// whole FP32 multiply + add in one cycle. Synthesis only, not part of the design.
module fp_mac_wrap (
    input  wire        clk,
    input  wire [31:0] m_in,
    input  wire [31:0] b_in,
    input  wire [31:0] x_in,
    output reg  [31:0] result,
    output reg         exception
);
    reg  [31:0] m_q, b_q, x_q;
    wire [31:0] r;
    wire        e;

    always @(posedge clk) begin
        m_q       <= m_in;
        b_q       <= b_in;
        x_q       <= x_in;
        result    <= r;
        exception <= e;
    end

    LUT_MAC_Module mac (
        .M_value(m_q), .B_value(b_q), .X_value(x_q),
        .Exception(e), .Overflow(), .Underflow(),
        .result(r)
    );
endmodule
