module dff #(
    parameter bit ASYNC = 0
)(
    input  logic clk,
    input  logic rst_n,
    input  logic d,
    
    output logic q
);  
    // generate if
    if (ASYNC) begin : d_async
        always_ff @(posedge clk or negedge rst_n) begin
            if (!rst_n) q <= '0;
            else        q <= d;
        end
    end else begin : d_sync
        always_ff @(posedge clk) begin
            if (!rst_n) q <= '0;
            else        q <= d;
        end
    end
endmodule