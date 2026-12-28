module sync_fifo #(
    parameter int WIDTH = 8,
    parameter int DEPTH = 8
)(
    input  logic clk,
    input  logic rst_n,

    input  logic wr_en,
    input  logic rd_en,

    input  logic [WIDTH-1:0] wr_data,
    output logic [WIDTH-1:0] rd_data,

    output logic full,
    output logic empty
);
    logic [WIDTH-1:0] mem [DEPTH];
    logic [$clog2(DEPTH)-1:0] wr_ptr, rd_ptr;

    logic [$clog2(DEPTH+1)-1:0] count;
    assign full  = (count == DEPTH);
    assign empty = (count == 0);

    logic do_wr, do_rd;
    assign do_wr = wr_en && !full;
    assign do_rd = rd_en && !empty;

    // count, ptr
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            count  <= 0;
            wr_ptr <= 0;
            rd_ptr <= 0;
        end else begin
            case ({do_wr, do_rd})
                2'b00: begin  // nothing
                end
                2'b01: begin  // read
                    count  <= count - 1;
                    rd_ptr <= rd_ptr + 1;
                end
                2'b10: begin  // write
                    count  <= count + 1;
                    wr_ptr <= wr_ptr + 1;
                end
                2'b11: begin  // read + write
                    rd_ptr <= rd_ptr + 1;
                    wr_ptr <= wr_ptr + 1;
                end
            endcase
        end
    end

    // mem, data
    always_ff @(posedge clk) begin
        if (do_wr) mem[wr_ptr] <= wr_data;
        if (do_rd) rd_data <= mem[rd_ptr];
    end
endmodule