module tff (
    input  logic clk,
    input  logic rst_n,
    input  logic t,

    output logic q
);
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) q <= '0;
        else        q <= t ? ~q : q;
    end
endmodule