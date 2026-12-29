module wr_ctrl #(
    parameter int DEPTH = 8
)(
    input  logic wr_clk,
    input  logic wr_rst_n,
    input  logic wr_en,

    input  logic [$clog2(DEPTH):0] rd_gray_sync,
    output logic [$clog2(DEPTH):0] wr_ptr,
    output logic [$clog2(DEPTH):0] wr_gray,

    output logic full,
    output logic do_wr
);  
    localparam int AW = $clog2(DEPTH);
    assign full  = (wr_gray == {~rd_gray_sync[AW:AW-1], rd_gray_sync[AW-2:0]});
    assign do_wr = (wr_en && !full);

    logic [$clog2(DEPTH):0] wr_ptr_next;
    assign wr_ptr_next = wr_ptr + do_wr;

    always_ff @(posedge wr_clk or negedge wr_rst_n) begin
        if (!wr_rst_n) begin
            wr_ptr  <= 0;
            wr_gray <= 0;
        end else begin
            if (do_wr) begin
                wr_ptr  <= wr_ptr_next;
                wr_gray <= wr_ptr_next ^ (wr_ptr_next >> 1);
            end
        end
    end
endmodule