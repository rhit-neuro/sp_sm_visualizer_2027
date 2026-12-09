// hprime_unit.v : one synapse slot's h' unit (2 cycles), unsigned fixed point.
//   h' = a_r * h + (ap ? k_h : 0)
//   h and k_h are 2.13 (15 bits), a_r is 0.16 (16 bits).
// Cycle 1 (start high): multiply and pick the k_h term.  Cycle 2: add.
// done_flag goes high after cycle 2 and stays high until the next step_en.
// ap_seen keeps the AP this slot used, so the testbench can check it.
module hprime_unit (
    input  wire        clk,
    input  wire        rst,
    input  wire        step_en,
    input  wire        start,
    input  wire        ap,
    input  wire [15:0] a_r,
    input  wire [14:0] k_h,
    output reg  [14:0] h,
    output reg         done_flag,
    output reg         ap_seen
);
    reg [30:0] prod;
    reg [14:0] kterm;
    reg        stage2;

    always @(posedge clk) begin
        if (rst) begin
            h         <= 0;
            done_flag <= 0;
            ap_seen   <= 0;
            stage2    <= 0;
            prod      <= 0;
            kterm     <= 0;
        end else begin
            stage2 <= 0;
            if (step_en) begin
                done_flag <= 0;
            end
            // cycle 1
            if (start) begin
                prod <= h * a_r;
                if (ap)
                    kterm <= k_h;
                else
                    kterm <= 0;
                ap_seen <= ap;
                stage2  <= 1;
            end
            // cycle 2
            if (stage2) begin
                h         <= prod[30:16] + kterm;
                done_flag <= 1;
            end
        end
    end
endmodule
