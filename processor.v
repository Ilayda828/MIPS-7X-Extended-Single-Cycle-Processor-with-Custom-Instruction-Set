
module processor;
    reg [31:0] pc;
    reg clk;

    // 32 bytes data memory and instruction memory, same style as the given project files
    reg [7:0] datmem [0:31];
    reg [7:0] mem    [0:31];

    // Register file: 3 read ports / 1 write port
    reg [31:0] registerfile [0:31];

    wire [31:0] instruc;
    wire [5:0]  opcode, funct;
    wire [4:0]  rs, rt, rd, shamt;
    wire [15:0] imm16;
    wire [25:0] target26;

    wire [31:0] readdata1, readdata2, readdata3;
    wire [31:0] signext_imm, zeroext_shamt;
    wire [31:0] alu_b;
    wire [31:0] alu_result;
    wire        alu_zero, alu_negative, alu_overflow;

    wire [31:0] pc_plus_4;
    wire [31:0] branch_offset_shifted;
    wire [31:0] branch_address;
    wire [31:0] jump_address;
    wire [31:0] next_pc;

    wire [31:0] memory_read_data;
    wire        mem_equal;
    wire [31:0] comparator_result;
    wire [31:0] rt_plus_1;
    wire [31:0] memory_write_data;
    wire [4:0]  write_register;
    wire [31:0] write_data;

    // Control signals
    wire [1:0] regdst;
    wire [1:0] alusrc;
    wire [1:0] memtoreg;
    wire       regwrite_control;
    wire       memread;
    wire       memwrite_control;
    wire       branch_beq;
    wire       is_bnem;
    wire       is_bclean;
    wire       is_balnpos;
    wire       is_swn;
    wire [1:0] storesrc;
    wire [2:0] alucontrol;

    // Status register: loaded every positive clock edge from ALU flags
    reg status_z;
    reg status_n;
    reg status_v;

    wire bclean_taken;
    wire balnpos_taken;
    wire bnem_taken;
    wire beq_taken;
    wire regwrite_final;
    wire memwrite_final;

    integer i;

    // Instruction fetch
    assign instruc  = {mem[pc[4:0]], mem[pc[4:0]+1], mem[pc[4:0]+2], mem[pc[4:0]+3]};
    assign opcode   = instruc[31:26];
    assign rs       = instruc[25:21];
    assign rt       = instruc[20:16];
    assign rd       = instruc[15:11];
    assign shamt    = instruc[10:6];
    assign funct    = instruc[5:0];
    assign imm16    = instruc[15:0];
    assign target26 = instruc[25:0];

    // Register file reads
    assign readdata1 = registerfile[rs]; // rs
    assign readdata2 = registerfile[rt]; // rt
    assign readdata3 = registerfile[rd]; // rd, needed by bnem and swand

    // Immediate paths
    assign signext_imm   = {{16{imm16[15]}}, imm16};
    assign zeroext_shamt = {27'b0, shamt};

    // ALUSrc MUX: 00 rt, 01 signExt(imm), 10 zeroExt(shamt), 11 zero
    assign alu_b = (alusrc == 2'b00) ? readdata2 :
                   (alusrc == 2'b01) ? signext_imm :
                   (alusrc == 2'b10) ? zeroext_shamt :
                                       32'b0;

    // ALU
    alu32 alu1(alu_result, readdata1, alu_b, alu_zero, alu_negative, alu_overflow, alucontrol);

    // PC address calculations
    assign pc_plus_4             = pc + 32'd4;
    assign branch_offset_shifted = signext_imm << 2;
    assign branch_address        = pc_plus_4 + branch_offset_shifted;
    assign jump_address          = {pc_plus_4[31:28], target26, 2'b00};

    // Data memory read, ALU result is address
    assign memory_read_data = {datmem[alu_result[4:0]], datmem[alu_result[4:0]+1],
                               datmem[alu_result[4:0]+2], datmem[alu_result[4:0]+3]};

    // Comparator used by lwseq and bnem
    assign mem_equal         = (memory_read_data == readdata2);
    assign comparator_result = {31'b0, mem_equal};

    // Store-data MUX
    assign rt_plus_1 = readdata2 + 32'd1;
    assign memory_write_data = (storesrc == 2'b00) ? readdata2 :
                               (storesrc == 2'b01) ? rt_plus_1 :
                               (storesrc == 2'b10) ? readdata3 :
                                                     readdata2;

    // Write-register MUX: 00 rt, 01 rd, 10 $31
    assign write_register = (regdst == 2'b00) ? rt :
                            (regdst == 2'b01) ? rd :
                            (regdst == 2'b10) ? 5'd31 :
                                                rt;

    // Write-data MUX: 00 ALU, 01 Memory, 10 Comparator result, 11 PC+4
    assign write_data = (memtoreg == 2'b00) ? alu_result :
                        (memtoreg == 2'b01) ? memory_read_data :
                        (memtoreg == 2'b10) ? comparator_result :
                        (memtoreg == 2'b11) ? pc_plus_4 :
                                              alu_result;

    // Control unit
    control cont(
        opcode, funct,
        regdst, alusrc, memtoreg,
        regwrite_control, memread, memwrite_control,
        branch_beq, is_bnem, is_bclean, is_balnpos, is_swn,
        storesrc, alucontrol
    );

    // Conditional logic
    assign beq_taken     = branch_beq && alu_zero;
    assign bnem_taken    = is_bnem && (~mem_equal);
    assign bclean_taken  = is_bclean && (~status_z) && (~status_n) && (~status_v);
    assign balnpos_taken = is_balnpos && (status_z || status_n);

    // swn writes only when N bit in Status Register is 1
    assign memwrite_final = memwrite_control && ((!is_swn) || status_n);

    // balnpos writes link only when its condition is true
    assign regwrite_final = regwrite_control && ((!is_balnpos) || balnpos_taken);

    // PCSrc MUX priority:
    // bnem register target > J-type conditional target > beq branch > sequential
    assign next_pc = bnem_taken ? readdata3 :
                     (bclean_taken || balnpos_taken) ? jump_address :
                     beq_taken ? branch_address :
                                 pc_plus_4;

    // Memory write
    always @(posedge clk) begin
        if (memwrite_final) begin
            datmem[alu_result[4:0]]     <= memory_write_data[31:24];
            datmem[alu_result[4:0] + 1] <= memory_write_data[23:16];
            datmem[alu_result[4:0] + 2] <= memory_write_data[15:8];
            datmem[alu_result[4:0] + 3] <= memory_write_data[7:0];
        end
    end

    // Register write and Status Register update
    always @(negedge clk) begin
        status_z <= alu_zero;
        status_n <= alu_negative;
        status_v <= alu_overflow;
    end

    // Register write 
    always @(posedge clk) begin
        if (regwrite_final && (write_register != 5'd0)) begin
            registerfile[write_register] <= write_data;
        end
    end

    // Load PC on negative edge, following the original project style
    always @(negedge clk) begin
        pc <= next_pc;
    end

    // Initialize data memory, instruction memory and registers
    initial begin
        $readmemh("initDM.dat", datmem);
        $readmemh("initIM.dat", mem);
        $readmemh("initReg.dat", registerfile);

        for (i = 0; i < 31; i = i + 1) begin
            $display("IM[%0d]=%h  DM[%0d]=%h  R[%0d]=%h", i, mem[i], i, datmem[i], i, registerfile[i]);
        end
    end

initial begin
     pc = 32'hFFFFFFFF; 
     #1;                
     pc = 0;            

     status_z = 0;
     status_n = 0;
     status_v = 0;
     #400 $finish;
 end

    initial begin
        clk = 0;
        forever #20 clk = ~clk;
    end

    initial begin
        $monitor($time,
            " PC=%h INST=%h ALU=%h ZNV=%b%b%b EQ=%b MEMW=%b REGW=%b WREG=%d WDATA=%h R1=%h R2=%h R3=%h R31=%h",
            pc, instruc, alu_result, status_z, status_n, status_v, mem_equal,
            memwrite_final, regwrite_final, write_register, write_data,
            registerfile[1], registerfile[2], registerfile[3], registerfile[31]);
    end
endmodule
