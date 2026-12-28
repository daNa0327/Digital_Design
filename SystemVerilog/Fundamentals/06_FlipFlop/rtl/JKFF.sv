module jkff (
    input  logic clk,
    input  logic rst_n,
    input  logic j, k,

    output logic q
);
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) q <= '0;
        else begin
            case ({j, k})
                2'b00: q <= q;
                2'b01: q <= '0;
                2'b10: q <= '1;
                2'b11: q <= ~q;
            endcase
        end
    end
endmodule