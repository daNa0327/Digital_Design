import uvm_pkg::*;
`include "uvm_macros.svh"

module async_fifo_sva #(
    parameter int WIDTH = 8,
    parameter int DEPTH = 8
)(
    input logic wr_clk,   rd_clk,
    input logic wr_rst_n, rd_rst_n,
    input logic wr_en,    rd_en,

    input logic [WIDTH-1:0] wr_data,
    input logic [WIDTH-1:0] rd_data,

    input logic full,
    input logic empty,

    input logic [$clog2(DEPTH):0] wr_ptr, rd_ptr,
    input logic [$clog2(DEPTH):0] wr_gray, rd_gray,
    input logic [$clog2(DEPTH):0] wr_gray_sync, rd_gray_sync,
    input logic do_wr, do_rd
);
    // 1. 막히면 움직이지 않는다
    a_full:    assert property (@(posedge wr_clk) disable iff (!wr_rst_n) full && wr_en |=> $stable(wr_ptr))
        else `uvm_error("SVA", "wr_ptr moved when full")
    a_empty:   assert property (@(posedge rd_clk) disable iff (!rd_rst_n) empty && rd_en |=> $stable(rd_ptr) && $stable(rd_data))
        else `uvm_error("SVA", "read happened when empty")

    // 2. Gray는 한 번에 최대 1비트만 바뀐다
    a_wr_gray: assert property (@(posedge wr_clk) disable iff (!wr_rst_n) $onehot0(wr_gray ^ $past(wr_gray)))
        else `uvm_error("SVA", "wr_gray changed more than 1 bit")
    a_rd_gray: assert property (@(posedge rd_clk) disable iff (!rd_rst_n) $onehot0(rd_gray ^ $past(rd_gray)))
        else `uvm_error("SVA", "rd_gray changed more than 1 bit")

    // 3. 동기화는 받는 쪽 클럭으로 정확히 2클럭 걸린다
    a_wr2rd:   assert property (@(posedge rd_clk) disable iff (!rd_rst_n) ##2 (wr_gray_sync == $past(wr_gray, 2)))
        else `uvm_error("SVA", "wr_gray_sync is not wr_gray delayed by 2 rd_clk")
    a_rd2wr:   assert property (@(posedge wr_clk) disable iff (!wr_rst_n) ##2 (rd_gray_sync == $past(rd_gray, 2)))
        else `uvm_error("SVA", "rd_gray_sync is not rd_gray delayed by 2 wr_clk")
endmodule

bind async_fifo async_fifo_sva #(.WIDTH(WIDTH), .DEPTH(DEPTH)) u_sva (.*);