module traffic_fsm #(
    parameter int G_TIME = 10,
    parameter int Y_TIME = 2
)(
    input  logic clk,
    input  logic rst_n,
    input  logic tick,

    output logic HG, HY, HR, VG, VY, VR
);  
    typedef enum logic [1:0] {HG_VR, HY_VR, HR_VG, HR_VY} state_t;
    state_t state, next;

    logic [$clog2(G_TIME > Y_TIME ? G_TIME : Y_TIME)-1:0] cnt;

    logic done;
    assign done = (state == HY_VR || state == HR_VY) ? cnt == Y_TIME-1 : cnt == G_TIME-1;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= HG_VR;
            cnt   <= '0;
        end
        else begin
            state <= next;
            if (tick) begin
                if (done) cnt <= '0;
                else      cnt <= cnt + 1; 
            end
        end
    end

    always_comb begin
        next = state;
        if (tick) begin
            unique case (state)
                HG_VR: if (done) next = HY_VR;
                HY_VR: if (done) next = HR_VG;
                HR_VG: if (done) next = HR_VY;
                HR_VY: if (done) next = HG_VR;
            endcase
        end
    end

    always_comb begin
        unique case (state)
            HG_VR: {HG, HY, HR, VG, VY, VR} = 6'b100_001;
            HY_VR: {HG, HY, HR, VG, VY, VR} = 6'b010_001;
            HR_VG: {HG, HY, HR, VG, VY, VR} = 6'b001_100;
            HR_VY: {HG, HY, HR, VG, VY, VR} = 6'b001_010;
        endcase
    end
endmodule