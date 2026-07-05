// Control unit for standard single-cycle MIPS subset + custom instructions:
// lwseq, bnem, swand, swinc, swn, bclean, balnpos
module control(
    input  [5:0] opcode,
    input  [5:0] funct,
    output reg [1:0] regdst,     // 00: rt, 01: rd, 10: $31
    output reg [1:0] alusrc,     // 00: ReadData2, 01: SignExt(imm16), 10: ZeroExt(shamt), 11: zero
    output reg [1:0] memtoreg,   // 00: ALU, 01: DataMem, 10: comparator result, 11: PC+4
    output reg       regwrite,
    output reg       memread,
    output reg       memwrite,
    output reg       branch_beq,
    output reg       is_bnem,
    output reg       is_bclean,
    output reg       is_balnpos,
    output reg       is_swn,
    output reg [1:0] storesrc,   // 00: ReadData2, 01: ReadData2+1, 10: ReadData3(rd)
    output reg [2:0] alucontrol
);
    // Opcodes
    localparam OP_RTYPE   = 6'd0;
    localparam OP_LW      = 6'd35;
    localparam OP_SW      = 6'd43;
    localparam OP_BEQ     = 6'd4;
    localparam OP_SWINC   = 6'd44;
    localparam OP_SWN     = 6'd38;
    localparam OP_BCLEAN  = 6'd25;
    localparam OP_BALNPOS = 6'd29;

    // Custom R-type funct codes
    localparam F_LWSEQ = 6'd22;
    localparam F_BNEM  = 6'd25;
    localparam F_SWAND = 6'd45;

    always @(*) begin
        // Defaults: safe NOP-like behavior
        regdst     = 2'b00;
        alusrc     = 2'b00;
        memtoreg   = 2'b00;
        regwrite   = 1'b0;
        memread    = 1'b0;
        memwrite   = 1'b0;
        branch_beq = 1'b0;
        is_bnem    = 1'b0;
        is_bclean  = 1'b0;
        is_balnpos = 1'b0;
        is_swn     = 1'b0;
        storesrc   = 2'b00;
        alucontrol = 3'b010; // ADD by default

        case (opcode)
            OP_RTYPE: begin
                case (funct)
                    F_LWSEQ: begin
                        // R[rd] = (Mem[R[rs] + zeroExt(shamt)] == R[rt]) ? 1 : 0
                        regdst     = 2'b01; // rd
                        alusrc     = 2'b10; // zero-extended shamt
                        memtoreg   = 2'b10; // comparator result
                        regwrite   = 1'b1;
                        memread    = 1'b1;
                        alucontrol = 3'b010; // address = rs + shamt
                    end
                    F_BNEM: begin
                        // if Mem[R[rs] + zeroExt(shamt)] != R[rt], PC = R[rd]
                        alusrc     = 2'b10; // zero-extended shamt
                        memread    = 1'b1;
                        is_bnem    = 1'b1;
                        alucontrol = 3'b010; // address = rs + shamt
                    end
                    F_SWAND: begin
                        // Mem[R[rs] AND R[rt]] = R[rd]
                        memwrite   = 1'b1;
                        storesrc   = 2'b10; // write ReadData3(rd)
                        alucontrol = 3'b000; // address = rs AND rt
                    end
                    6'd32: begin // add
                        regdst     = 2'b01;
                        regwrite   = 1'b1;
                        alucontrol = 3'b010;
                    end
                    6'd34: begin // sub
                        regdst     = 2'b01;
                        regwrite   = 1'b1;
                        alucontrol = 3'b110;
                    end
                    6'd36: begin // and
                        regdst     = 2'b01;
                        regwrite   = 1'b1;
                        alucontrol = 3'b000;
                    end
                    6'd37: begin // or
                        regdst     = 2'b01;
                        regwrite   = 1'b1;
                        alucontrol = 3'b001;
                    end
                    6'd42: begin // slt
                        regdst     = 2'b01;
                        regwrite   = 1'b1;
                        alucontrol = 3'b111;
                    end
                    default: begin
                        // unsupported R-type => NOP
                    end
                endcase
            end

            OP_LW: begin
                regdst     = 2'b00; // rt
                alusrc     = 2'b01; // sign-ext imm
                memtoreg   = 2'b01; // memory read data
                regwrite   = 1'b1;
                memread    = 1'b1;
                alucontrol = 3'b010;
            end

            OP_SW: begin
                alusrc     = 2'b01; // sign-ext imm
                memwrite   = 1'b1;
                storesrc   = 2'b00; // rt
                alucontrol = 3'b010;
            end

            OP_BEQ: begin
                branch_beq = 1'b1;
                alucontrol = 3'b110; // compare rs - rt
            end

            OP_SWINC: begin
                // Mem[R[rs] + SignExt(imm)] = R[rt] + 1
                alusrc     = 2'b01;
                memwrite   = 1'b1;
                storesrc   = 2'b01; // rt + 1
                alucontrol = 3'b010;
            end

            OP_SWN: begin
                // if Status[N] == 1, Mem[R[rs]] = R[rt]
                alusrc     = 2'b11; // zero, address = rs + 0
                memwrite   = 1'b1;  // gated with N in processor
                is_swn     = 1'b1;
                storesrc   = 2'b00;
                alucontrol = 3'b010;
            end

            OP_BCLEAN: begin
                // if Z=0 & N=0 & V=0, PC = JumpAddress
                is_bclean  = 1'b1;
            end

            OP_BALNPOS: begin
                // if Z=1 or N=1, PC = JumpAddress and R[31] = PC+4
                is_balnpos = 1'b1;
                regdst     = 2'b10; // $31
                memtoreg   = 2'b11; // PC+4
                regwrite   = 1'b1;  // gated with condition in processor
            end

            default: begin
                // unsupported opcode => NOP
            end
        endcase
    end
endmodule