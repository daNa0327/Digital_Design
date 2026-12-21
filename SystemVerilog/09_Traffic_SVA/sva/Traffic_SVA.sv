// 과제: 신호등 SVA checker
module traffic_sva (
    input logic clk,
    input logic rst_n,
    input logic tick,
    input logic done,

    input logic HG, HY, HR, VG, VY, VR,

    input logic [1:0] state
);
    // 1. 두 방향이 동시에 초록이 되는 일은 없다.
    p_no_both_green: assert property (@(posedge clk) disable iff (!rst_n) !(HG && VG)) else $error("both directions green");

    // 2. 가로 신호등(HG, HY, HR)은 항상 하나만 켜져 있다. 세로도 마찬가지야.
    p_h_onehot: assert property (@(posedge clk) disable iff (!rst_n) $onehot({HG, HY, HR})) else $error("H light not onehot");
    p_v_onehot: assert property (@(posedge clk) disable iff (!rst_n) $onehot({VG, VY, VR})) else $error("V light not onehot");

    // 3. tick이 0이면 다음 클럭에 상태가 그대로다.
    p_hold_no_tick: assert property (@(posedge clk) disable iff (!rst_n) !tick |=> $stable(state)) else $error("state changed without tick");

    // 4. tick && done이면 다음 클럭에 상태가 바뀐다.
    p_move_on_done: assert property (@(posedge clk) disable iff (!rst_n) tick && done |=> !($stable(state))) else $error("state not changed on tick && done");

endmodule

bind traffic_fsm traffic_sva u_sva (.*);