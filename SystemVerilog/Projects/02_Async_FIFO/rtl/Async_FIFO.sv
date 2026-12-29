module async_fifo #(
    parameter int WIDTH = 8,
    parameter int DEPTH = 8
)(
    input  logic wr_clk,   rd_clk,
    input  logic wr_rst_n, rd_rst_n,
    input  logic wr_en,    rd_en,

    input  logic [WIDTH-1:0] wr_data,
    output logic [WIDTH-1:0] rd_data,

    output logic full,
    output logic empty
);
    logic [$clog2(DEPTH):0] wr_ptr, rd_ptr;             // binary
    logic [$clog2(DEPTH):0] wr_gray, rd_gray;           // gray
    logic [$clog2(DEPTH):0] wr_gray_sync, rd_gray_sync; // 2단 동기화
    logic do_wr, do_rd;

    wr_ctrl #(.DEPTH(DEPTH)) u_wr_ctrl (.*);
    rd_ctrl #(.DEPTH(DEPTH)) u_rd_ctrl (.*);

    sync_2ff #(.WIDTH($clog2(DEPTH)+1)) u_sync_wr2rd (.clk(rd_clk), .rst_n(rd_rst_n), .d(wr_gray), .q(wr_gray_sync));
    sync_2ff #(.WIDTH($clog2(DEPTH)+1)) u_sync_rd2wr (.clk(wr_clk), .rst_n(wr_rst_n), .d(rd_gray), .q(rd_gray_sync));

    logic [WIDTH-1:0] mem [DEPTH];

    always_ff @(posedge wr_clk) begin
        if (do_wr) mem[wr_ptr[$clog2(DEPTH)-1:0]] <= wr_data;
    end

    always_ff @(posedge rd_clk) begin
        if (do_rd) rd_data <= mem[rd_ptr[$clog2(DEPTH)-1:0]];
    end
endmodule