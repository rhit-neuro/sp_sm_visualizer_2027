// delay_line.v : a pulse that goes in comes out LAT cycles later.
// Used as a stand-in for blocks we don't build here (ionic, g', V update, ...).
module delay_line #(
    parameter LAT = 1
)(
    input  wire clk,
    input  wire rst,
    input  wire in,
    output wire out
);
    reg [LAT-1:0] sr;
    integer i;
    always @(posedge clk) begin
        if (rst) begin
            sr <= 0;
        end else begin
            sr[0] <= in;
            for (i = 1; i < LAT; i = i + 1) begin
                sr[i] <= sr[i-1];
            end
        end
    end
    assign out = sr[LAT-1];
endmodule
