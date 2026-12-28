module priority_encoder_4x2 (
    input  logic en,
    input  logic [3:0] in,

    output logic [1:0] out,
    output logic valid
);
    always_comb begin
        out   = '0;
        if (en) begin
            priority casez (in) // casez 를 쓰면 ?(상관없음)을 쓸 수 있다.
                4'b1???: out = 2'b11;
                4'b01??: out = 2'b10;
                4'b001?: out = 2'b01;
                4'b0001: out = 2'b00;
                default: out = 2'b00;
            endcase
        end

        valid = en & |in; // en은 1이고 in의 4비트 중 하나라도 1인가
    end
endmodule