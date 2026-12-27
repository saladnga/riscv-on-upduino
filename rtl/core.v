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

    // System: ecall, ebreak (stop the CPU) and the CSR instructions (funct3 != 000)
    wire isSYSTEM = (instr[6:0] == 7'b1110011);

    // Registers: the same bits in every format
    wire [4:0] rs1Id = instr[19:15]; // source register 1
    wire [4:0] rs2Id = instr[24:20]; // source register 2
    wire [4:0] rdId = instr[11:7]; // destination register

    // Operation: funct3 picks it, funct7 (bit 30) tells ADD/SUB and SRL/SRA apart
    wire [2:0] funct3 = instr[14:12];
    wire [6:0] funct7 = instr[31:25];

    // CSR instruction: SYSTEM opcode with funct3 != 000; the CSR address is the top 12 bits
    wire isCSR = isSYSTEM && (funct3 != 3'b000);
    wire [11:0] csrId = instr[31:20];

    // Illegal instruction: the opcode is not one of the 11 RV32I opcodes
    wire isKnownOpcode = isALUimm | isALUreg | isAUIPC | isBranch | isFENCE | isJAL | isJALR | isLoad | isLUI | isStore | isSYSTEM;

    wire badShiftImm = (isALUimm && (funct3 == 3'b001) && (funct7 != 7'b0000000)) || (isALUimm && (funct3 == 3'b101) && (funct7 != 7'b0000000) && (funct7 != 7'b0100000));
    wire badALUreg = isALUreg && (funct7 != 7'b0000000) && !((funct7 == 7'b0100000) && ((funct3 == 3'b000) || (funct3 == 3'b101)));
    wire badLoad = isLoad && ((funct3 == 3'b011) || (funct3 == 3'b110) || (funct3 == 3'b111));
    wire badStore = isStore && (funct3 >= 3'b011);
    wire badBranch = isBranch && ((funct3 == 3'b010) || (funct3 == 3'b011));
    wire badJALR = isJALR && (funct3 != 3'b000);
    wire badFENCE = isFENCE && (funct3 != 3'b000) && (funct3 != 3'b001);

    wire isValidPriv = (instr == 32'h00000073) || (instr == 32'h00100073) || (instr == 32'h30200073) || (instr == 32'h10500073);
    wire badSystem = isSYSTEM && (((funct3 == 3'b000) && !isValidPriv) || funct3 == 3'b100);
    wire csrExists = (csrId >= 12'hF11 && csrId <= 12'hF15) || // mvendorid, marchid, mimpid, mhartid, mconfigptr
                     (csrId == 12'h300) || (csrId == 12'h301) || (csrId == 12'h304) || (csrId == 12'h305) || (csrId == 12'h310) || // mstatus, misa, mie, mtvec, mstatush
                     (csrId >= 12'h323 && csrId <= 12'h33F) || // mhpmevent3–31
                     (csrId >= 12'h340 && csrId <= 12'h344) || // mscratch, mepc, mcause, mtval, mip
                     (csrId >= 12'hB00 && csrId <= 12'hB1F) || (csrId >= 12'hB80 && csrId <= 12'hB9F) || // mcycle, minstret, mhpmcounter3h–31h
                     (csrId >= 12'hC00 && csrId <= 12'hC02) || (csrId >= 12'hC80 && csrId <= 12'hC82); //cycle, time, instreth
    // Write: the new value; skipped for csrrs/csrrc (funct3[1] = 1) when the rs1 field is 0
    wire csrWrite = isCSR && !(funct3[1] && rs1Id == 5'd0);
    wire badCSR = isCSR && (!csrExists || (csrId[11:10] == 2'b11 && csrWrite));

    wire isIllegal = ~isKnownOpcode || badShiftImm || badALUreg || badLoad || badStore || badBranch || badJALR || badFENCE || badSystem || badCSR;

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
    // 6b. CSR (Zicsr)                                                                                  //
    // - rd gets the old CSR value; the CSR gets rs1/uimm written (W), its bits set (S) or cleared (C). //
    // - csrrs/csrrc with rs1 = x0 and csrrsi/csrrci with uimm = 0 only read: the CSR is not written.   //
    // - Machine-mode CSRs below; any other CSR reads 0 for now (illegal instruction once traps exist). //
    // ------------------------------------------------------------------------------------------------ //

    // Writable CSRs: only the bits that can change are stored
    reg mstatusMIE; // mstatus bit 3: interrupts enabled
    reg mstatusMPIE; // mstatus bit 7: MIE before the last trap
    reg [31:2] mtvecBase; // trap handler address 
    reg [31:0] mscratch; // free for the trap handler
    reg [31:2] mepc; // address of the instruction that trapped
    reg [31:0] mcause; // why the trap happened
    reg [31:0] mtval; // extra info about the trap
    reg [63:0] mcycle; // clock cycles
    reg [63:0] minstret; // instructions retired
    reg [63:0] timeCount; // wall clock, 12MHz ticks
    wire [63:0] mcycleInc = mcycle + 1;
    wire [63:0] minstretInc = minstret + 1;

    // Read: the old value of the CSR at csrId
    reg [31:0] csrOld;
    always @(*) begin
        case (csrId)
            12'h300: csrOld = {19'b0, 2'b11, 3'b0, mstatusMPIE, 3'b0, mstatusMIE, 3'b0}; // mstatus: MPP (12:11) is always 11 (machine mode only)
            12'h301: csrOld = 32'h40000100; // misa: MXL = 1 (32-bit), extension I
            12'h305: csrOld = {mtvecBase, 2'b00}; // mtvec
            12'h340: csrOld = mscratch; // mscratch
            12'h341: csrOld = {mepc, 2'b00}; // mepc
            12'h342: csrOld = mcause; // mcause
            12'h343: csrOld = mtval; // mtval
            12'hB00, 12'hC00: csrOld = mcycle[31:0]; // mcycle, cycle
            12'hB80, 12'hC80: csrOld = mcycle[63:32]; // mcycleh, cycleh
            12'hB02, 12'hC02: csrOld = minstret[31:0]; // minstret, instret
            12'hB82, 12'hC82: csrOld = minstret[63:32]; // minstreth, instreth
            12'hC01: csrOld = timeCount[31:0]; // time
            12'hC81: csrOld = timeCount[63:32]; // timeh
            // mie (304), mip (344): no interrupts yet; mstatush (310): nothing on this core;
            // mvendorid, marchid, mimpid, mhartid, mconfigptr (F11-F15): 0 = not given / hart 0
            default: csrOld = 32'b0; 
        endcase
    end

    wire [31:0] csrIn = funct3[2] ? {27'b0, rs1Id} : rs1; // immediate form: the 5 bits in the rs1 field
    wire [31:0] csrNew = (funct3[1:0] == 2'b01) ? csrIn:
                         (funct3[1:0] == 2'b10) ? (csrOld | csrIn):
                         (csrOld & ~csrIn);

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
                                isCSR ? csrOld :
                                aluOut;
    wire writeBackEn = isALUreg || isALUimm || isJAL || isJALR || isLUI || isAUIPC || isCSR;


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

    // ------------------------------------------------------------------------------------------------ //
    // 8b. Traps                                                                                        //
    // - Illegal instruction, ECALL, misaligned jump target, misaligned load / store address.           //
    // ------------------------------------------------------------------------------------------------ //

    wire isECALL = (instr == 32'h00000073);
    wire isEBREAK = (instr == 32'h00100073);
    wire isMRET = (instr == 32'h30200073);

    wire misalignedFetch = (isJAL || isJALR || (isBranch && takeBranch)) && nextPC[1];
    wire misalignedAddr = (memHalfwordAccess && loadstoreAddr[0]) || (!memHalfwordAccess && !memByteAccess && loadstoreAddr[1:0] != 2'b00);
    wire misalignedLoad = isLoad && misalignedAddr;
    wire misalignedStore = isStore && misalignedAddr;

    wire isTrap = (isIllegal || isECALL || isEBREAK || misalignedFetch || misalignedLoad || misalignedStore);
    
    // ----------------------------------------------------------------------------------------------- //
    // 9. State machine                                                                                //
    // - FETCH_INSTR -> WAIT_INSTR -> FETCH_REGS -> EXECUTE -> back to FETCH_INSTR.                    //
    // - Loads go EXECUTE -> LOAD -> WAIT_DATA; stores go EXECUTE -> STORE -> WAIT_DATA.               //
    // - Each WAIT holds mem_valid until mem_ready.                                                    //
    // - Traps (illegal, ECALL, EBREAK, misaligned) jump to mtvec; MRET returns; FENCE, WFI do nothing.
    // - On reset: PC = PROGADDR_RESET, mem_valid = 0, state = FETCH_INSTR.                            //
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
            // Machine-mode reset: interrupts off, no trap cause, trap handler at 0
            mstatusMIE <= 0;
            mstatusMPIE <= 0;
            mcause <= 0;
            mtvecBase <= 0;
            mcycle <= 0;
            minstret <= 0;
            timeCount <= 0;
        end else begin
            // Every clock: both clocks tick (a CSR write in EXECUTE below replaces mcycle)
            mcycle <= mcycleInc;
            timeCount <= timeCount + 1;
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
                // Trap: illegal, ECALL, EBREAK, misaligned -> mtvec. MRET -> mepc. WFI: no-op
                EXECUTE: begin
                    if (isTrap) begin
                        mepc <= PC[31:2];
                        mcause <= isIllegal ? 32'd2 : 
                                  misalignedFetch ? 32'd0 :
                                  isECALL ? 32'd11 :
                                  isEBREAK ? 32'd3 :
                                  misalignedLoad ? 32'd4 :
                                  32'd6;
                        mtval <= isIllegal ? instr : 
                                 misalignedFetch ? nextPC :
                                 (isECALL | isEBREAK) ? 32'd0 :
                                 misalignedLoad ? loadstoreAddr :
                                 loadstoreAddr;
                        mstatusMPIE <= mstatusMIE;
                        mstatusMIE <= 1'b0;
                        PC <= {mtvecBase, 2'b00};
                        state <= FETCH_INSTR;
                    end else if (isMRET) begin
                        PC <= {mepc, 2'b00};
                        mstatusMIE <= mstatusMPIE;
                        mstatusMPIE <= 1'b1;
                        minstret <= minstretInc;
                        state <= FETCH_INSTR;
                    end else begin
                        // Write the result into rd (never into x0, it must stay 0)
                        if (writeBackEn && rdId != 0) begin
                            RegisterBank[rdId] <= writeBackData;
                        end
                        // Write the CSR (read-only CSRs and read-only bits ignore the write)
                        if (csrWrite) begin
                            case (csrId)
                                12'h300: begin
                                    mstatusMIE <= csrNew[3];
                                    mstatusMPIE <= csrNew[7];
                                end
                                12'h305: mtvecBase <= csrNew[31:2];
                                12'h340: mscratch <= csrNew;
                                12'h341: mepc <= csrNew[31:2];
                                12'h342: mcause <= csrNew;
                                12'h343: mtval <= csrNew;
                                12'hB00: mcycle <= {mcycle[63:32], csrNew}; // mcycle: low half
                                12'hB80: mcycle <= {csrNew, mcycle[31:0]}; // mcycle: high half
                                default: ;
                            endcase
                        end
                        // Count the instruction: a CSR write to minstret/minstreth replaces that half afterwards
                        minstret <= (csrWrite && csrId == 12'hB02) ? {minstret[63:32], csrNew} : (csrWrite && csrId == 12'hB82) ? {csrNew, minstret[31:0]} : minstretInc;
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
