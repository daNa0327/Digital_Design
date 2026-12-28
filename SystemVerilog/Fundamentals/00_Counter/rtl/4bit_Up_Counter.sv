module counter #(
    parameter int WIDTH = 4
)(
    input logic clk,
    input logic rst,
    input logic en,

    output logic [WIDTH-1:0] count,
    output logic max
);
    always_ff @(posedge clk or posedge rst) begin
        if      (rst) count <= '0;
        else if (en)  count <= count + 1;
    end

    always_comb begin
        max = (count == '1);
    end
endmodule