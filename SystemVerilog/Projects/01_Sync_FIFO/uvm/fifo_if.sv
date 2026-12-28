interface fifo_if #(
    parameter int WIDTH = 8
)(
    input logic clk
);
    logic rst_n, wr_en, rd_en;
    
    logic [WIDTH-1:0] wr_data, rd_data;
    
    logic full, empty;

    clocking cb @(posedge clk);
        default input #1step output #2;
        output wr_en, rd_en, wr_data;   // TB가 넣는 신호
        input  rd_data, full, empty;   // TB가 읽는 신호
    endclocking
endinterface