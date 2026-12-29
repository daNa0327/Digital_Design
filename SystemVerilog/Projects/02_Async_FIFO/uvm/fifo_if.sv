interface fifo_if #(
    parameter int WIDTH = 8
)(
    input logic wr_clk,
    input logic rd_clk
);
    logic wr_rst_n, rd_rst_n;
    logic wr_en, rd_en;
    
    logic [WIDTH-1:0] wr_data, rd_data;
    
    logic full, empty;

    clocking wr_cb @(posedge wr_clk);
        default input #1step output #2;
        output wr_en, wr_data;
        input  full;
    endclocking

    clocking rd_cb @(posedge rd_clk);
        default input #1step output #2;
        output rd_en;
        input  rd_data, empty;
    endclocking
endinterface