import uvm_pkg::*;
`include "uvm_macros.svh"

module sync_fifo_sva #(
    parameter int WIDTH = 8,
    parameter int DEPTH = 8
)(
    input logic clk,
    input logic rst_n,

    input logic wr_en,
    input logic rd_en,

    input logic [WIDTH-1:0] rd_data,

    input logic full,
    input logic empty,

    input logic [$clog2(DEPTH)-1:0] wr_ptr, rd_ptr,
    input logic [$clog2(DEPTH+1)-1:0] count,
    input logic do_wr, do_rd
);  
    a_range: assert property (@(posedge clk) disable iff (!rst_n) count <= DEPTH)
        else `uvm_error("SVA", "count > DEPTH")
    a_full:	assert property (@(posedge clk) disable iff (!rst_n) full && wr_en |=> $stable(wr_ptr))
        else `uvm_error("SVA", "wr_ptr moved when full")
    a_empty: assert property (@(posedge clk) disable iff (!rst_n) empty && rd_en |=> $stable(rd_ptr) && $stable(rd_data))
        else `uvm_error("SVA", "read happened when empty")
    a_both:	assert property (@(posedge clk) disable iff (!rst_n) do_wr && do_rd |=> $stable(count))
        else `uvm_error("SVA", "count changed on read + write")
endmodule

bind sync_fifo sync_fifo_sva #(.WIDTH(WIDTH), .DEPTH(DEPTH)) u_sva (.*);