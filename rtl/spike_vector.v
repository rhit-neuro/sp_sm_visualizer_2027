// spike_vector.v
// The shared spike vector used by design A and design B.
//   s_prev = who spiked LAST step (read by every synapse this step)
//   s_next = who spikes THIS step (each neuron sets its bit on compare)
// On step_en:  s_prev <= s_next,  s_next <= 0
module spike_vector #(
    parameter N = 32
)(
    input  wire         clk,
    input  wire         rst,
    input  wire         step_en,    // cycle 0 of a step: swap
    input  wire         cmp_en,     // compare cycle: neurons write their spike bit
    input  wire [N-1:0] spike_in,   // spike_in[i] = 1 if neuron i crossed threshold
    output reg  [N-1:0] s_prev
);
    reg [N-1:0] s_next;

    always @(posedge clk) begin
        if (rst) begin
            s_prev <= 0;
            s_next <= 0;
        end else if (step_en) begin
            s_prev <= s_next;
            s_next <= 0;
        end else if (cmp_en) begin
            s_next <= s_next | spike_in;
        end
    end
endmodule
