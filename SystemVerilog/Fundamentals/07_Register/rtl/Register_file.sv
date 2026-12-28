module register_file #(
    parameter int WIDTH = 8,
    parameter int DEPTH = 4
)(  
    input  logic clk,
    input  logic rst_n,

    input  logic [$clog2(DEPTH)-1:0] raddr1,
    input  logic [$clog2(DEPTH)-1:0] raddr2,
    output logic [WIDTH-1:0] rdata1,
    output logic [WIDTH-1:0] rdata2,

    input  logic we,
    input  logic [$clog2(DEPTH)-1:0] waddr,
    input  logic [WIDTH-1:0] wdata
);
    logic [WIDTH-1:0] mem [DEPTH];

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) mem <= '{default: '0};
        else if (we && (waddr != 0)) mem[waddr] <= wdata;
    end
    assign rdata1 = mem[raddr1];
    assign rdata2 = mem[raddr2];
endmodule