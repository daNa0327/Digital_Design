module rd_ctrl #(
    parameter int DEPTH = 8
)(
    input  logic rd_clk,
    input  logic rd_rst_n,
    input  logic rd_en,

    input  logic [$clog2(DEPTH):0] wr_gray_sync,
    output logic [$clog2(DEPTH):0] rd_ptr,
    output logic [$clog2(DEPTH):0] rd_gray,

    output logic empty,
    output logic do_rd
);  
    assign empty = (rd_gray == wr_gray_sync);
    assign do_rd = (rd_en && !empty);

    logic [$clog2(DEPTH):0] rd_ptr_next;
    assign rd_ptr_next = rd_ptr + do_rd;

    always_ff @(posedge rd_clk or negedge rd_rst_n) begin
        if (!rd_rst_n) begin
            rd_ptr  <= 0;
            rd_gray <= 0;
        end else begin
            if (do_rd) begin
                rd_ptr  <= rd_ptr_next;
                rd_gray <= rd_ptr_next ^ (rd_ptr_next >> 1);
            end
        end
    end
endmodule