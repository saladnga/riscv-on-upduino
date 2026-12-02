// RISC-V CPU built from scratch. Multi-cycle: each instructions goes through a small state machine (fetch, read registers, execute, and memory access for loads and stores)

`timescale 1ns/1ps
`default_nettype none

module core #(
    parameter PROGADDR_RESET = 32'h0000_0000 // Address of the first instruction
) (
    input wire clk,
    input wire resetn,
    
    // Memory bus: 1 request at a time. Hold mem_valid until mem_ready
    output reg mem_valid,
    output reg mem_instr, // 1 when fetching an instruction
    input wire mem_ready,
    output reg [31:0] mem_addr,
    output reg [31:0] mem_wdata,
    output reg [3:0] mem_wstrb, // which bytes to write (0000 = read)
    input wire [31:0] mem_rdata
);
    // ---------------------------------------------------------------------------- //
    // 1. Program counter and current instruction                                   //
    // - (PC = address of the instruction being executed; instr = its 32 bits.)     //
    // ---------------------------------------------------------------------------- //
    reg [31:0] PC;
    reg [31:0] instr;

    // ---------------------------------------------------------------------------------------------------- //
    // 2. Decoder                                                                                           //
    // - The 7 low bits (opcode) say which of the 11 instruction types it is (isALUreg, isALUimm, isBranch, // 
    // isJALR, isJAL, isAUIPC, isLUI, isLoad, isStore, isFENCE, isSYSTEM). rs1Id, rs2Id, rdId say which     //
    // registers; funct3 / funct7 say which operation. The immediate is rebuilt and sign-extended           //
    // according to the format: Iimm, Simm, Bimm, Uimm, Jimm.                                               //
    //----------------------------------------------------------------------------------------------------- //
    // Instruction word, R-type (e.g. add x3, x1, x2):
    //
    //  31      25 24   20 19   15 14  12 11    7 6       0
    // +----------+-------+-------+------+-------+---------+
    // |  funct7  |  rs2  |  rs1  |funct3|  rd   | opcode  |
    // |  7 bits  | 5 bits| 5 bits|3 bits| 5 bits| 7 bits  |
    // +----------+-------+-------+------+-------+---------+
    //
    // opcode: which type of instruction (isALUreg, isLoad, ...)
    // rd: destination register: where the result goes
    // funct3: which operation inside that type (add, xor, ...)
    // rs1: source register 1
    // rs2: source register 2
    // funct7: extra operation bits; only bit 30 is used (ADD/SUB, SRL/SRA)

    // Instruction type: the 7 low bits (opcode)
    // ALU registers: rd <= rs1 OP rs2 (add, sub, and, or, xor, sll, srl, sra, slt, sltu)
    wire isALUreg = (instr[6:0] == 7'b0110011);

    // ALU immediate: rd <= rs1 OP Iimm (addi, andi, ori, xori, slli, srli, srai, slti, sltiu)
    wire isALUimm = (instr[6:0] == 7'b0010011);

    // Branch: if (rs1 OP rs2) PC <= PC + Bimm (beq, bne, blt, bge, bltu, bgeu)
    wire isBranch = (instr[6:0] == 7'b1100011);

    // Jump and link register: rd <= PC + 4; PC <= rs1 + Iimm (function return, ret)
    wire isJALR = (instr[6:0] == 7'b1100111);

    // Jump and link: rd <= PC + 4; PC <= PC + Jimm (function call, j)
    wire isJAL = (instr[6:0] == 7'b1101111);

    // Add upper immediate to PC: rd <= PC + Uimm (PC-relative addresses)
    wire isAUIPC = (instr[6:0] == 7'b0010111);

    // Load upper immediate: rd <= Uimm (upper 20 bits of a constant)
    wire isLUI = (instr[6:0] == 7'b0110111);

    // Load: rd <= mem[rs1 + Iimm] (lb, lh, lw, lbu, lhu)
    wire isLoad = (instr[6:0] == 7'b0000011);

    // Store: mem[rs1 + Simm] <= rs2 (sb, sh, sw)
    wire isStore = (instr[6:0] == 7'b0100011);

    // Fence: memory ordering for multicore; does nothing on one core
    wire isFENCE = (instr[6:0] == 7'b0001111);

    // System: ecall, ebreak (stop the CPU)
    wire isSYSTEM = (instr[6:0] == 7'b1110011);

    // Registers: the same bits in every format
    wire [4:0] rs1Id = instr[19:15]; // source register 1
    wire [4:0] rs2Id = instr[24:20]; // source register 2
    wire [4:0] rdId = instr[11:7]; // destination register

    // Operation: funct3 picks it, funct7 (bit 30) tells ADD/SUB and SRL/SRA apart
    wire [2:0] funct3 = instr[14:12];
    wire [6:0] funct7 = instr[31:25];

    // Immediates: one per format; instr[31] is the sign bit
    // I-type (addi, lw, jalr): one source register, so the immediate
    // takes the funct7 + rs2 bits
    //  31                 20 19   15 14  12 11    7 6       0
    // +---------------------+-------+------+-------+---------+
    // |     imm[11:0]       |  rs1  |funct3|  rd   | opcode  |
    // +---------------------+-------+------+-------+---------+
    //
    // S-type (sw): needs rs2 but no rd, so the immediate is split:
    // imm[11:5] in the funct7 bits, imm[4:0] in the rd bits
    //  31      25 24   20 19   15 14  12 11    7 6       0
    // +----------+-------+-------+------+-------+---------+
    // |imm[11:5] |  rs2  |  rs1  |funct3|imm[4:0]| opcode |
    // +----------+-------+-------+------+-------+---------+
    //
    // Sign extension: copy instr[31] into all the upper bits,
    // 21 copies + 11 bits = 32 bits
    wire [31:0] Iimm = {{21{instr[31]}}, instr[30:20]};
    wire [31:0] Simm = {{21{instr[31]}}, instr[30:25], instr[11:7]};

    // B-type (beq, bne, ...): like S, but the immediate is a jump distance.
    // Targets are always even, so bit 0 is not stored (always 0):
    // the 12 stored bits give a 13-bit offset, +/- 4 KB
    //  31   30      25 24  20 19  15 14 12 11      8   7    6      0
    // +-------+--------+------+------+-----+--------+-------+--------+
    // |imm[12]|imm[10:5]| rs2 | rs1  | f3  |imm[4:1]|imm[11]| opcode |
    // +-------+--------+------+------+-----+--------+-------+--------+
    //
    // J-type (jal): only rd, so the immediate takes bits 31..12;
    // 20 stored bits + bit 0 = 21-bit offset, +/- 1 MB
    //  31     30          21  20      19        12 11    7 6      0
    // +-------+-------------+-------+-------------+-------+--------+
    // |imm[20]|  imm[10:1]  |imm[11]| imm[19:12]  |  rd   | opcode |
    // +-------+-------------+-------+-------------+-------+--------+
    //
    // The bits are shuffled so each one sits in the same place as in
    // the S-type or I-type format (less wiring in hardware)
    wire [31:0] Bimm = {{20{instr[31]}}, instr[7], instr[30:25], instr[11:8], 1'b0};
    wire [31:0] Jimm = {{12{instr[31]}}, instr[19:12], instr[20], instr[30:21], 1'b0};

    // U-type (lui, auipc): the upper 20 bits, already in place;
    // the low 12 bits are 0 (no sign extension needed)
    //  31                          12 11    7 6      0
    // +------------------------------+-------+--------+
    // |          imm[31:12]          |  rd   | opcode |
    // +------------------------------+-------+--------+
    wire [31:0] Uimm = {instr[31], instr[30:12], {12{1'b0}}};

    // ----------------------------------------------------------------------------------------------------- //
    // 3. Register bank                                                                                      //
    // - 32 registers x0..x31; x0 always reads 0. rs1 and rs2 hold the two source values, read in FETCH_REGS.//
    // ------------------------------------------------------------------------------------------------------//

    // 32 registers of 32 bits: RegisterBank[n] is register xn
    reg [31:0] RegisterBank [0:31];

    // The two source values of the current instruction, read in FETCH_REGS
    reg [31:0] rs1; // = RegisterBank[rs1Id] 
    reg [31:0] rs2; // = RegisterBank[rs2Id]

    // Every register starts at 0 (x0 stays 0 because nothing will ever write it)
    integer i;
    initial begin
        for (i=0; i<32; i = i + 1) begin
            RegisterBank[i] = 0;
        end
    end

    // ------------------------------------------------------------------------- //
    // 4. ALU                                                                    //
    // - aluOut = rs1 OP rs2 (register form) or rs1 OP Iimm (immediate form).    //
    // - funct3 picks the operation. Bit 30 picks SUB (register form only) and   //
    // SRA / SRAI (both forms). Shift amount = low 5 bits.                       //
    // ------------------------------------------------------------------------- //

    // ALU inputs: the first is always rs1; the second is rs2 (register form, add x3, x1, x2) or the immediate (immediate form, addi x3, x1, 5)
    wire [31:0] aluIn1 = rs1;
    wire [31:0] aluIn2 = isALUreg ? rs2 : Iimm;

    // Shift amount (0...31): low 5 bits of rs2 (sll) or of the immediate (slli), which sits in instr[24:20]
    wire [4:0] shamt = isALUreg ? rs2[4:0] : instr[24:20];

    // The ALU: aluOut = aluIn1 OP aluIn2, OP picked by funct3
    // (combinational: always @(*) gives a circuit with no clock, no flip-flop)
    //   funct3 | operation
    //   000    | ADD / SUB (SUB only in register form, funct7[5] = 1)
    //   001    | shift left (SLL)
    //   010    | signed compare < (SLT:  1 if true, 0 if false)
    //   011    | unsigned compare < (SLTU)
    //   100    | XOR
    //   101    | shift right: logical (SRL) or arithmetic (SRA, funct7[5] = 1)
    //   110    | OR
    //   111    | AND
    reg [31:0] aluOut;
    always @(*) begin
        case (funct3)
            // instr[5] = 1 only in register form (opcode 0110011, not 0010011): in addi, bit 30 belongs to the immediate, so it must not mean SUB
            3'b000: aluOut = (funct7[5] & instr[5]) ? (aluIn1 - aluIn2) : (aluIn1 + aluIn2);
            3'b001: aluOut = aluIn1 << shamt;
            3'b010: aluOut = ($signed(aluIn1) < $signed(aluIn2));
            3'b011: aluOut = (aluIn1 < aluIn2);
            3'b100: aluOut = (aluIn1 ^ aluIn2);

            // >>> on a signed value copies the sign bit in from the left.
            // Both sides of ?: must be $signed, or Verilog treats the whole expression as unsigned and >>> becomes >>

            3'b101: aluOut = funct7[5] ? ($signed(aluIn1) >>> shamt): ($signed(aluIn1) >> shamt);
            3'b110: aluOut = (aluIn1 | aluIn2);
            3'b111: aluOut = (aluIn1 & aluIn2);
        endcase
    end

    // ---------------------------------------------------------------------------------------------------- //
    // 5. Branch test                                                                                       //
    // - TakeBranch = 1 when the branch condition holds: BEQ, BNE, BLT, BGE, BLTU, BGEU (picked by funct3). //
    // ---------------------------------------------------------------------------------------------------- //
    
    // takeBranch = 1 when the branch condition holds (funct3 picks the comparison)
    //   funct3 | instruction | condition
    //   000    | BEQ         | rs1 == rs2
    //   001    | BNE         | rs1 != rs2
    //   100    | BLT         | rs1 <  rs2 (signed)
    //   101    | BGE         | rs1 >= rs2 (signed)
    //   110    | BLTU        | rs1 <  rs2 (unsigned)
    //   111    | BGEU        | rs1 >= rs2 (unsigned)
    // 010 and 011 are not branches: default gives 0 (without it, synthesis would make a latch)
    reg takeBranch;
    always @(*) begin
        case (funct3)
            3'b000: takeBranch = (rs1 == rs2);
            3'b001: takeBranch = (rs1 != rs2);
            3'b100: takeBranch = ($signed(rs1) < $signed(rs2));
            3'b101: takeBranch = ($signed(rs1) >= $signed(rs2));
            3'b110: takeBranch = (rs1 < rs2);
            3'b111: takeBranch = (rs1 >= rs2);
            default: takeBranch = 1'b0;
        endcase
    end

    // ---------------------------------------------------------------------------------------- //
    // 6. Next PC
    // - PC + 4 normally; PC + Bimm for a taken branch; PC + Jimm for JAL; rs1 + Iimm for JALR.
    // ---------------------------------------------------------------------------------------- //

    // JALR target = rs1 + Iimm with bit 0 cleared
    wire [31:0] jalrTarget = rs1 + Iimm;
    wire [31:0] nextPC = (isBranch && takeBranch) ? PC + Bimm :
                         isJAL ? PC + Jimm :
                         isJALR ? {jalrTarget[31:1], 1'b0} :
                         PC + 4;

    // ------------------------------------------------------------------------------------------------ //
    // 7. Write-back                                                                                    //
    // - The value written into rd: the ALU result, PC + 4 (JAL / JALR), Uimm (LUI), PC + Uimm (AUIPC), // 
    // or the loaded data (loads).                                                                      //
    // - Never written when rd is x0.                                                                   //
    // ------------------------------------------------------------------------------------------------ //

    // ALU instructions write the ALU results; JAL / JALR write the return address PC + 4
    wire [31:0] writeBackData = (isJAL || isJALR) ? (PC + 4) : 
                                isLUI ? Uimm :
                                isAUIPC ? (PC + Uimm):
                                aluOut;
    wire writeBackEn = isALUreg || isALUimm || isJAL || isJALR || isLUI || isAUIPC;


    // -------------------------------------------------------------------------------------------------- //
    // 8. Load and store                                                                                  //
    // - Address = rs1 + Iimm (load) or rs1 + Simm (store).                                               //
    // - Load: pick the byte / halfword from the word and sign- or zero-extend it (LB, LH, LW, LBU, LHU). //
    // - Store: move the data to the right byte position and set mem_wstrb so only those bytes            //
    // are written (SB, SH, SW).                                                                          //
    // -------------------------------------------------------------------------------------------------- //

    // Address of the data: rs1 + Iimm for loads (lw x1, 8(x2) -> x2 + 8), rs1 + Simm for stores
    wire [31:0] loadstoreAddr = rs1 + (isStore ? Simm : Iimm);

    // funct3[1:0] says the size: 00 = byte, 01 = halfword, 10 = word
    wire memByteAccess = (funct3[1:0] == 2'b00);
    wire memHalfwordAccess = (funct3[1:0] == 2'b01);

    // Memory always returns a whole word; the low 2 address bits pick the part
    // addr[1] picks the halfword: 0 = bits 15:0, 1 = bits 31:16
    // addr[0] picks the byte inside that halfword
    wire [15:0] loadHalfword = loadstoreAddr[1] ? mem_rdata[31:16] : mem_rdata[15:0];
    wire [7:0] loadByte = loadstoreAddr[0] ? loadHalfword[15:8] : loadHalfword[7:0];

    // Fill the upper bits with the sign bit (LB, LH: funct3[2] = 0) or with 0 (LBU, LHU: funct3[2] = 1)
    wire loadSign = !funct3[2] & (memByteAccess ? loadByte[7] : loadHalfword[15]);

    // The value written into rd by a load
    wire [31:0] loadData = memByteAccess ? {{24{loadSign}}, loadByte} :
                           memHalfwordAccess ? {{16{loadSign}}, loadHalfword} :
                           mem_rdata;

    // Store memory writes a whole word, but only the bytes whose mem_wstrb bit is 1
    // storeData copies rs2's byte (SB) or halfword (SH) into every place it could go
    // storeMask then picks the only place that is really written
    wire [31:0] storeData = memByteAccess ? {4{rs2[7:0]}} :
                            memHalfwordAccess ? {2{rs2[15:0]}} :
                            rs2;
    
    // SB: 0001, 0010, 0100 or 1000 (one byte, picked by addr[1:0])
    // SH: 0011 or 1100 (low or high half, picked by addr[1])
    // SW: 1111 (all 4 bytes)
    wire [3:0] storeMask = memByteAccess ? (4'b0001 << loadstoreAddr[1:0]) :
                           memHalfwordAccess ? (loadstoreAddr[1] ? 4'b1100 : 4'b0011) :
                           4'b1111;

    // ----------------------------------------------------------------------------------------------- //
    // 9. State machine                                                                                //
    // - FETCH_INSTR -> WAIT_INSTR -> FETCH_REGS -> EXECUTE -> back to FETCH_INSTR.                    //
    // - Loads go EXECUTE -> LOAD -> WAIT_DATA; stores go EXECUTE -> STORE -> WAIT_DATA.               //
    // - Each WAIT holds mem_valid until mem_ready.                                                    //
    // - On reset: PC = PROGADDR_RESET, mem_valid = 0, state = FETCH_INSTR.                            //
    // - EBREAK and ECALL (isSYSTEM) stop the CPU, FENCE does nothing.                                 //
    // ----------------------------------------------------------------------------------------------- //
    localparam FETCH_INSTR = 0;
    localparam WAIT_INSTR = 1;
    localparam FETCH_REGS = 2;
    localparam EXECUTE = 3;
    localparam LOAD = 4;
    localparam WAIT_DATA = 5;
    localparam STORE = 6;
    reg [2:0] state;

    always @(posedge clk) begin
        if (!resetn) begin
            PC <= PROGADDR_RESET;
            state <= FETCH_INSTR;
            mem_valid <= 0;
            mem_instr <= 0;
            mem_addr <= 0;
            mem_wdata <= 0;
            mem_wstrb <= 0;
        end else begin
            case (state)
                // Ask memory for the instruction at PC
                FETCH_INSTR: begin
                    mem_valid <= 1; // request memory
                    mem_instr <= 1; // this request in an instruction fetch
                    mem_addr <= PC; // address of the instruction
                    mem_wstrb <= 4'b0000; // read, write no bytes
                    state <= WAIT_INSTR;
                end
                // Wait for memory; mem_valid stays 1 until mem_ready
                WAIT_INSTR: begin
                    if (mem_ready) begin
                        instr <= mem_rdata; // keep the instruction
                        mem_valid <= 0; // request done
                        mem_instr <= 0;
                        state <= FETCH_REGS;
                    end
                end
                // Read rs1 and rs2
                FETCH_REGS: begin
                    rs1 <= RegisterBank[rs1Id];
                    rs2 <= RegisterBank[rs2Id];
                    state <= EXECUTE;
                end
                // Execute and move to next instruction
                // EBREAK / ECALL (isSYSTEM): stay in EXECUTE forever, the CPU stops
                EXECUTE: begin
                    // Write the result into rd (never into x0, it must stay 0)
                    if (writeBackEn && rdId != 0) begin
                        RegisterBank[rdId] <= writeBackData;
                    end
                    if (!isSYSTEM) begin
                        PC <= nextPC;
                        state <= isLoad ? LOAD : isStore ? STORE : FETCH_INSTR; // loads and stores still use memory
                    end
                end
                // Ask memory for the data word at loadstoreAddr (rounded down to a multiple of 4, like the fetch)
                LOAD: begin
                    mem_valid <= 1;
                    mem_addr <= {loadstoreAddr[31:2], 2'b00};
                    mem_wstrb <= 4'b0000; // read
                    state <= WAIT_DATA;
                end
                // Send the data and the byte mask; memory writes only the bytes whose mask bit is 1
                STORE: begin
                    mem_valid <= 1;
                    mem_addr <= {loadstoreAddr[31:2], 2'b00};
                    mem_wdata <= storeData;
                    mem_wstrb <= storeMask;
                    state <= WAIT_DATA;
                end
                // Wait for memory, then write the loaded value into rd
                WAIT_DATA: begin
                    if (mem_ready) begin
                        if (isLoad && rdId != 0) begin // a store also waits here, but writes no registers
                            RegisterBank[rdId] <= loadData;
                        end
                        mem_valid <= 0;
                        state <= FETCH_INSTR;
                    end
                end
            endcase
        end
    end

endmodule
