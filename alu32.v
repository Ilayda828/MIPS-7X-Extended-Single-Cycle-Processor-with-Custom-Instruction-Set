// 32-bit ALU extended with Zero, Negative and Overflow flags
module alu32(sum, a, b, zout, nout, vout, gin);
    output reg [31:0] sum;
    input  [31:0] a, b;
    input  [2:0] gin;
    output zout;
    output nout;
    output vout;

    reg overflow_reg;

    always @(*) begin
        overflow_reg = 1'b0;
        case (gin)
            3'b010: begin // ADD
                sum = a + b;
                overflow_reg = (~a[31] & ~b[31] & sum[31]) | (a[31] & b[31] & ~sum[31]);
            end
            3'b110: begin // SUB: a - b
                sum = a + (~b) + 32'b1;
                overflow_reg = (~a[31] & b[31] & sum[31]) | (a[31] & ~b[31] & ~sum[31]);
            end
            3'b111: begin // SLT
                sum = ($signed(a) < $signed(b)) ? 32'd1 : 32'd0;
            end
            3'b000: sum = a & b; // AND
            3'b001: sum = a | b; // OR
            default: sum = 32'b0;
        endcase
    end

    assign zout = (sum == 32'b0);
    assign nout = sum[31];
    assign vout = overflow_reg;
endmodule
