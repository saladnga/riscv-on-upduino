// Self-checking testbench for the core
// Checks that the CPU fetches instructions in order (address 0, 4, 8, ...) up to EBREAK, then stops fetching (the CPU halted)

`timescale 1ns/1ps
`default_nettype none

module soc_tb;
    reg clk = 0;
    reg resetn = 0;
    test_soc dut (
        .clk(clk),
        .resetn(resetn)
    );
    always #1 clk = ~clk;

    initial begin
        $dumpfile("build/tests/core.vcd");
        $dumpvars(0, soc_tb);
        // Release reset, except for the decode test: it checks the decoder alone and must not run decode.S (its jump would loop forever)
        #20 if (!$test$plusargs("decode") && !$test$plusargs("system")) resetn = 1;
    end

    integer k = 0; // how many instructions have been fetched
    reg halted = 0; // 1 once EBREAK has been fetched
    reg [31:0] expAddr = 0; // where the next fetch should be: 0 at start, then previous + 4

    // The previous instruction (still in instr during the next fetch) was a jump: the next address is not previous + 4, 
    // so it is not checked here (each jump test checks the registers at the end instead)
    wire prevJump = (k > 0) && (dut.cpu.isJAL || dut.cpu.isJALR || dut.cpu.isBranch || dut.cpu.isTrap || dut.cpu.isMRET);
    always @(posedge clk) begin
        if (dut.mem_valid && dut.mem_ready && dut.mem_instr) begin
            if (halted) begin
                $fatal(1, "FAIL: CPU did not halt, fetched again at address %h", dut.mem_addr);
            end
            if (!prevJump && dut.mem_addr != expAddr) begin
                $fatal(1, "FAIL: fetch %0d at address %h, expected %h", k, dut.mem_addr, expAddr);
            end
            if (dut.mem_rdata != dut.ram[dut.mem_addr[12:2]]) begin
                $fatal(1, "FAIL: fetch %0d got %h, RAM has %h", k, dut.mem_rdata, dut.ram[dut.mem_addr[12:2]]);
            end
            if (dut.mem_rdata == 32'h00100073) begin
                halted = 1;
            end
            expAddr = dut.mem_addr + 4;
            k = k + 1;
        end
    end

    initial #10000 $fatal(1, "FAIL: timeout");

    // EBREAK traps (mcause 3, mtval 0). One clock after the trap: check it, then hold the CPU in reset so it stops
    // (reset leaves the registers alone, so the register checks below still see the final values)
    reg ebreakSeen = 0; // 1 between EBREAK in EXECUTE and the check
    reg [31:0] ebreakPC; // its PC
    always @(negedge clk) begin
        if (ebreakSeen) begin
            if (dut.cpu.mcause != 3 || {dut.cpu.mepc, 2'b00} != ebreakPC || dut.cpu.mtval != 0 || dut.cpu.PC != {dut.cpu.mtvecBase, 2'b00}) begin
                $fatal(1, "FAIL: EBREAK at %h: mcause %0d, mepc %h, mtval %h, PC %h (expected 3, %h, 0, mtvec)", ebreakPC, dut.cpu.mcause, {dut.cpu.mepc, 2'b00}, dut.cpu.mtval, dut.cpu.PC, ebreakPC);
            end
            resetn = 0;
            ebreakSeen = 0;
        end
        if (resetn && dut.cpu.state == 3 && dut.cpu.isEBREAK) begin
            ebreakPC = dut.cpu.PC;
            ebreakSeen = 1;
        end
    end

    // Halt check: after EBREAK, 20 clocks with no fetch -> PASS
    initial begin
        wait (halted);
        repeat (20) @(posedge clk);
        $display("PASS: %0d instructions fetched in order, EBREAK trapped (mcause 3), CPU stopped", k);
        $finish;
    end

    // Decode check (Makefile passes +decode)
    // Answer table: which isXXX wire must be 1 for each instruction of tests/decode.S
    // Bit order: {ALUreg, ALUimm, Store, Load, Branch, JAL, JALR, LUI, AUIPC, FENCE, SYSTEM}
    reg [10:0] expType [0:10];
    initial begin
        expType[0] = 11'b10000000000; // add x3, x1, x2
        expType[1] = 11'b01000000000; // addi x4, x5, -5
        expType[2] = 11'b00100000000; // sw x6, 12(x7)
        expType[3] = 11'b00010000000; // lw x8, -4(x9)
        expType[4] = 11'b00001000000; // beq x10, x11, _start
        expType[5] = 11'b00000100000; // jal x1, _start
        expType[6] = 11'b00000010000; // jalr x12, 8(x13)
        expType[7] = 11'b00000001000; // lui x14, 0x12345
        expType[8] = 11'b00000000100; // auipc x15, 0x1
        expType[9] = 11'b00000000010; // fence
        expType[10] = 11'b00000000001; // ebreak
    end
    
    // Answer table: the immediate of each instruction (0 if it has none)
    reg [31:0] expImm [0:10];
    initial begin
        expImm[0] = 0; // add (R-type: no immediate)
        expImm[1] = -5; // addi Iimm
        expImm[2] = 12; // sw Simm
        expImm[3] = -4; // lw Iimm
        expImm[4] = -16; // beq Bimm = 0 - 16
        expImm[5] = -20; // jal Jimm = 0 - 20
        expImm[6] = 8; // jalr Iimm
        expImm[7] = 32'h12345000; // lui Uimm
        expImm[8] = 32'h00001000; // auipc Uimm
        expImm[9] = 0; // fence (no immediate used)
        expImm[10] = 0; // ebreak
    end

    // What the decoder says, in the same bit order
    wire [10:0] gotType = {dut.cpu.isALUreg, dut.cpu.isALUimm, dut.cpu.isStore, dut.cpu.isLoad, dut.cpu.isBranch, dut.cpu.isJAL, dut.cpu.isJALR, dut.cpu.isLUI, dut.cpu.isAUIPC, dut.cpu.isFENCE, dut.cpu.isSYSTEM};

    // The immediate of this instruction's format (0 if it has none)
    wire [31:0] gotImm = dut.cpu.isStore ? dut.cpu.Simm : 
                        dut.cpu.isBranch ? dut.cpu.Bimm : 
                        dut.cpu.isJAL ? dut.cpu.Jimm : 
                        (dut.cpu.isLUI || dut.cpu.isAUIPC) ? dut.cpu.Uimm : 
                        (dut.cpu.isALUimm || dut.cpu.isLoad || dut.cpu.isJALR) ? dut.cpu.Iimm : 
                        0;
    reg decode_test; // 1 when run with +decode
    integer d = 0; // which instruction of decode.S
    initial decode_test = $test$plusargs("decode");
    // The decoder is tested on its own, without running the program
    initial begin
        #30; // after soc.v has loaded the program into RAM
        if (decode_test) begin
            for (d = 0; d < 11; d = d + 1) begin
                dut.cpu.instr = dut.ram[d];
                #1; // let the decoder wires settle
                if (gotType != expType[d]) begin
                    $fatal(1, "FAIL: instruction %0d (%h) type %b, expected %b", d, dut.cpu.instr, gotType, expType[d]);
                end
                if (gotImm != expImm[d]) begin
                    $fatal(1, "FAIL: instruction %0d (%h) immediate %h, expected %h", d, dut.cpu.instr, gotImm, expImm[d]);
                end
                $display("decode %0d ok: %h", d, dut.cpu.instr);
            end
            $display("PASS: %0d instructions decoded correctly", d);
            $finish;
        end
    end

    // SYSTEM check (Makefile passes +system)
    // Like the decode check: the CPU stays in reset; words 0-15 of system.S are legal, words 16-29 illegal
    initial begin
        #30; // after soc.v has loaded the program into RAM
        if ($test$plusargs("system")) begin
            for (d = 0; d < 30; d = d + 1) begin
                dut.cpu.instr = dut.ram[d];
                #1; // let the decoder wires settle
                if (dut.cpu.isIllegal != (d >= 16)) begin
                    $fatal(1, "FAIL: word %0d (%h) isIllegal = %b, expected %b", d, dut.cpu.instr, dut.cpu.isIllegal, d >= 16);
                end
            end
            $display("PASS: system ok, 16 legal and 14 illegal SYSTEM words decoded correctly");
            $finish;
        end
    end

    // Register check (Makefile passes +regs)
    // Before the CPU starts, give register xn the value 1000 + n (x0 stays 0)
    // Then in EXECUTE, rs1 and rs2 must hold the values of registers rs1Id and rs2Id
    reg regs_test; // 1 when run with +regs
    integer n;
    initial begin
        regs_test = $test$plusargs("regs");
        #10; // after the core has cleared its registers at time 0
        if (regs_test) begin
            for (n = 1; n < 32; n = n + 1) begin
                dut.cpu.RegisterBank[n] = 1000 + n;
            end
        end
    end

    // Which registers the instruction names, taken straight from its bit
    // (not from the decoder, so a wrong rs1Id / rs2Id is caught too)
    wire [4:0] tbRs1 = dut.cpu.instr[19:15];
    wire [4:0] tbRs2 = dut.cpu.instr[24:20];
    // The values rs1 and rs2 should have
    wire [31:0] expRs1 = (tbRs1 == 0) ? 0 : 1000 + tbRs1;
    wire [31:0] expRs2 = (tbRs2 == 0) ? 0 : 1000 + tbRs2;

    integer r = 0; // how many instructions had their registers checked
    always @(posedge clk) begin
        // r < k: check each fetched instruction once (EXECUTE repeats after EBREAK)
        if (regs_test && dut.cpu.state == dut.cpu.EXECUTE && r < k) begin
            if (dut.cpu.rs1 != expRs1) begin
                $fatal(1, "FAIL: instruction %0d (%h) rs1 = x%0d = %0d, expected %0d", r, dut.cpu.instr, tbRs1, dut.cpu.rs1, expRs1);
            end
            if (dut.cpu.rs2 != expRs2) begin
                $fatal(1, "FAIL: instruction %0d (%h) rs2 = x%0d = %0d, expected %0d", r, dut.cpu.instr, tbRs2, dut.cpu.rs2, expRs2);
            end
            $display("regs %0d ok: x%0d = %0d, x%0d = %0d", r, tbRs1, dut.cpu.rs1, tbRs2, dut.cpu.rs2);
            r = r + 1;
        end
    end

    // ALU check (Makefile passes +alu)
    // After EBREAK, every register must hold the value in this table (registers not written stay 0, x0 included)
    reg [31:0] expReg [0:31];
    reg alu_test; // 1 when run with +alu
    integer j;
    initial begin
        alu_test = $test$plusargs("alu");
        for (j=0; j<32; j=j+1) begin
            expReg[j] = 0;
        end
        expReg[1] = 32'hfffffff0; // addi x1, x0, -16
        expReg[2] = 32'h00000014; // addi x2, x0, 20
        expReg[3] = 32'h00000004; // add
        expReg[4] = 32'hffffffdc; // sub
        expReg[5] = 32'hff000000; // sll
        expReg[6] = 32'h00000001; // slt
        expReg[7] = 32'h00000000; // sltu
        expReg[8] = 32'hffffffe4; // xor
        expReg[9] = 32'h00000fff; // srl
        expReg[10] = 32'hffffffff; // sra
        expReg[11] = 32'hfffffff4; // or
        expReg[12] = 32'h00000010; // and
        expReg[13] = 32'hfffffbf0; // addi
        expReg[14] = 32'h00000001; // slti
        expReg[15] = 32'h00000001; // sltiu
        expReg[16] = 32'hffffff0f; // xori
        expReg[17] = 32'hffffffff; // ori
        expReg[18] = 32'h000000f0; // andi
        expReg[19] = 32'hffffff00; // slli
        expReg[20] = 32'h0fffffff; // srli
        expReg[21] = 32'hffffffff; // srai
    end

    // Run after EBREAK, before the halt checks prints PASS (10 < 20 clocks)
    initial begin
        wait (halted);
        repeat (10) @(posedge clk);
        if (alu_test) begin
            for (j = 0; j < 32 ;j = j + 1 ) begin
                if (dut.cpu.RegisterBank[j] != expReg[j]) begin
                    $fatal(1, "FAIL: x%0d = %h, expected %h", j, dut.cpu.RegisterBank[j], expReg[j]);
                end
            end
            $display("alu ok: all 32 registers hold the expected values");
        end
    end

    // Jump check (Makefile passes +jump)
    // After EBREAK: the link registers hold the return addresses, the registers of the skipped instructions are still 0
    reg [31:0] expJump [0:31];
    reg jump_test; // 1 when run with +jump
    initial begin
        jump_test = $test$plusargs("jump");
        for (j = 0; j < 32; j = j + 1) begin
            expJump[j] = 0;
        end
         expJump[1] = 32'h00000004; // jal  x1  at 0x00: return address 0x04
        expJump[3] = 32'h00000018; // jalr x3  at 0x14: return address 0x18
        expJump[4] = 32'h00000020; // jal  x4  at 0x1c: return address 0x20
        expJump[5] = 32'h0000001d; // addi x5, x0, 0x1d
        expJump[7] = 32'h00000007; // addi x7 at 0x08: reached by the backward jump
        // x10, x11, x12 stay 0: their instructions are skipped
    end

    initial begin
        wait (halted);
        repeat (10) @(posedge clk);
        if (jump_test) begin
            for (j = 0; j < 32; j = j + 1) begin
                if (dut.cpu.RegisterBank[j] != expJump[j]) begin
                    $fatal(1, "FAIL: x%0d = %h, expected %h", j, dut.cpu.RegisterBank[j], expJump[j]);
                end
            end
            $display("jump ok: all 32 registers hold the expected values");
        end
    end

    // Branch check (Makefile passes +branch)
    // After EBREAK: skipped instructions left x10-x15 at 0, fall-through instruction set x20-x25 to 1
    // The loop counted x28 up to 5, and x31 (the fail path) is still 0
    reg [31:0] expBranch [0:31];
    reg branch_test; // 1 when run with +branch
    initial begin
        branch_test = $test$plusargs("branch");
        for (j = 0; j < 32; j = j + 1) begin
            expBranch[j] = 0;
        end
        expBranch[1] = 32'hffffffff; // addi x1, x0, -1
        expBranch[2] = 32'h00000001; // addi x2, x0, 1
        expBranch[28] = 32'h00000005; // loop counter
        expBranch[29] = 32'h00000005; // loop limit
        for (j = 20; j <= 25; j = j + 1) begin
            expBranch[j] = 32'h00000001; // not-taken branches fall through
        end
        // x10-x15 stays 0: taken branches skip them
    end

    initial begin
        wait (halted);
        repeat (10) @(posedge clk);
        if (branch_test) begin
            for (j = 0; j < 32; j = j + 1) begin
                if (dut.cpu.RegisterBank[j] != expBranch[j]) begin
                    $fatal(1, "FAIL: x%0d = %h, expected %h", j, dut.cpu.RegisterBank[j], expBranch[j]);
                end   
            end
            $display("branch ok: all 32 registers hold the expected values");
        end
    end

    // LUI, AUIPC check (Makefile passes +upper)
    // After EBREAK: LUI results have 12 zero low bits, AUIPC results include the instruction's own PC
    reg [31:0] expUpper [0:31];
    reg upper_test; // 1 when run with +upper
    initial begin
        upper_test = $test$plusargs("upper");
        for (j = 0; j < 32; j = j + 1) begin
            expUpper[j] = 0;
        end
        expUpper[1] = 32'h12345000; // lui x1, 0x12345
        expUpper[2] = 32'hfffff000; // lui x2, 0xfffff
        expUpper[3] = 32'h00000008; // auipc x3, 0 at 0x08
        expUpper[4] = 32'h0000100c; // auipc x4, 0x1 at 0x0c
        expUpper[5] = 32'hfffff010; // auipc x5, 0xfffff at 0x10
        expUpper[6] = 32'hdeadbeef; // lui x6, 0xdeadc + addi x6, x6, -0x111
        // x0 stays 0: lui x0 is not written
    end

    initial begin
        wait (halted);
        repeat (10) @(posedge clk);
        if (upper_test) begin
            for (j = 0; j < 32; j = j + 1) begin
                if (dut.cpu.RegisterBank[j] != expUpper[j]) begin
                    $fatal(1, "FAIL: x%0d = %h, expected %h", j, dut.cpu.RegisterBank[j], expUpper[j]);
                end
            end
            $display("upper ok: all 32 registers hold the expected values");
        end
    end

    // Load check (Makefile passes +load)
    // After EBREAK: each register holds the word / halfword / byte loaded from "data", sign- or zero-extended
    reg [31:0] expLoad [0:31];
    reg load_test; // 1 when run with +load
    initial begin
        load_test = $test$plusargs("load");
        for (j = 0; j < 32; j = j + 1) begin
            expLoad[j] = 0;
        end
        expLoad[5] = 32'h00000048; // la x5, data: data sits at 0x48, right after ebreak
        expLoad[6] = 32'h00000050; // x5 + 8
        expLoad[10] = 32'h8001ff7f; // lw 0(x5)
        expLoad[11] = 32'h12345678; // lw 4(x5)
        expLoad[12] = 32'h12345678; // lw -4(x6)
        expLoad[13] = 32'h0000007f; // lb byte 0 = 7f
        expLoad[14] = 32'hffffffff; // lb byte 1 = ff
        expLoad[15] = 32'h000000ff; // lbu byte 1 = ff, zero-extended
        expLoad[16] = 32'h00000001; // lbu byte 2 = 01
        expLoad[17] = 32'hffffff80; // lb byte 3 = 80, sign-extended
        expLoad[18] = 32'hffffff7f; // lh half 0 = ff7f, sign-extended
        expLoad[19] = 32'h0000ff7f; // lhu half 0 = ff7f, zero-extended
        expLoad[20] = 32'hffff8001; // lh half 1 = 8001, sign-extended
        expLoad[21] = 32'h00008001; // lhu half 1 = 8001, zero-extended
        expLoad[22] = 32'h923655f7; // add x22, x10, x11
    end

    initial begin
        wait (halted);
        repeat (10) @(posedge clk);
        if (load_test) begin
            for (j = 0; j < 32; j = j + 1) begin
                if (dut.cpu.RegisterBank[j] != expLoad[j]) begin
                    $fatal(1, "FAIL: x%0d = %h, expected %h", j, dut.cpu.RegisterBank[j], expLoad[j]);
                end
            end
            $display("load ok: all 32 registers hold the expected values");
        end
    end

    // Store check (Makefile passes +store)
    // After EBREAK: x20-x25 hold the 6 data words read back; each store changed only its own bytes
    // A store never writes a register: x4, x10, x13, x19, x28 (the store immediates sit where rd would be) stay 0
    reg [31:0] expStore [0:31];
    reg store_test; // 1 when run with +store
    initial begin
        store_test = $test$plusargs("store");
        for (j = 0; j < 32; j = j + 1) begin
            expStore[j] = 0;
        end
        expStore[1] = 32'h12345678; // li x1, 0x12345678
        expStore[5] = 32'h00000048; // la x5, data: data sits at 0x48, right after ebreak
        expStore[6] = 32'h00000060; // x5 + 24
        expStore[20] = 32'h12345678; // sw word 0
        expStore[21] = 32'haabb5678; // sh low half word 1
        expStore[22] = 32'h5678ccdd; // sh high half word 2
        expStore[23] = 32'haabb78dd; // sb byte 1 word 3
        expStore[24] = 32'h78bbccdd; // sb byte 3 word 4
        expStore[25] = 32'h12345678; // sw -4(x6) word 5
    end

    initial begin
        wait (halted);
        repeat (10) @(posedge clk);
        if (store_test) begin
            for (j = 0; j < 32; j = j + 1) begin
                if (dut.cpu.RegisterBank[j] != expStore[j]) begin
                    $fatal(1, "FAIL: x%0d = %h, expected %h", j, dut.cpu.RegisterBank[j], expStore[j]);
                end
            end
            $display("store ok: all 32 registers hold the expected values");
        end
    end

        // Illegal check (Makefile passes +illegal)
    // In each EXECUTE state, isIllegal must be 1 exactly for the words listed here, in this order
    reg [31:0] expIllegal [0:19];
    reg illegal_test; // 1 when run with +illegal
    integer nIllegal = 0; // illegal words seen so far
    initial begin
        illegal_test = $test$plusargs("illegal");
        expIllegal[0] = 32'h00000000; // all zeros
        expIllegal[1] = 32'hffffffff; // all ones
        expIllegal[2] = 32'h00000001; // compressed c.nop
        expIllegal[3] = 32'h0000000b; // custom-0
        expIllegal[4] = 32'h0000002f; // AMO
        expIllegal[5] = 32'h00000053; // OP-FP
        expIllegal[6] = 32'h023100b3; // mul x1, x2, x3: funct7 0000001 (M extension)
        expIllegal[7] = 32'h40001033; // sll with funct7 0100000
        expIllegal[8] = 32'h02001013; // slli shamt 32: imm[11:5] = 0000001
        expIllegal[9] = 32'h02005013; // srli with imm[11:5] = 0000001
        expIllegal[10] = 32'h42005013; // srai with imm[11:5] = 0100001
        expIllegal[11] = 32'h00003003; // load funct3 011 (ld, RV64)
        expIllegal[12] = 32'h00006003; // load funct3 110 (lwu, RV64)
        expIllegal[13] = 32'h00007003; // load funct3 111
        expIllegal[14] = 32'h10003023; // store funct3 011 (sd x0, 0x100(x0), RV64)
        expIllegal[15] = 32'h10004023; // store funct3 100
        expIllegal[16] = 32'h00002063; // branch funct3 010
        expIllegal[17] = 32'h00003063; // branch funct3 011
        expIllegal[18] = 32'h00829067; // jalr x0, 8(x5) with funct3 001
        expIllegal[19] = 32'h0000200f; // MISC-MEM funct3 010
    end

    always @(posedge clk) begin
        if (illegal_test && dut.cpu.state == 3 && dut.cpu.isIllegal) begin // 3 = EXECUTE
            if (nIllegal > 19 || dut.cpu.instr != expIllegal[nIllegal]) begin
                $fatal(1, "FAIL: isIllegal = 1 for %h at PC %h", dut.cpu.instr, dut.cpu.PC);
            end
            nIllegal = nIllegal + 1;
        end
    end

    // Trap check: one clock after a trap, mepc / mcause / mtval describe the trapped instruction and PC = mtvec
    reg trapSeen = 0; // 1 in the clock right after a trap
    reg trapIllegal; // the trapped instruction was illegal (else ecall)
    reg [31:0] trapPC; // its PC
    reg [31:0] trapInstr; // its bits
    integer nTrap = 0; // traps seen so far
    always @(posedge clk) begin
        if (illegal_test && trapSeen) begin
            if ({dut.cpu.mepc, 2'b00} != trapPC) begin
                $fatal(1, "FAIL: mepc = %h, expected %h", {dut.cpu.mepc, 2'b00}, trapPC);
            end
            if (dut.cpu.mcause != (trapIllegal ? 32'd2 : 32'd11)) begin
                $fatal(1, "FAIL: mcause = %0d at PC %h, expected %0d", dut.cpu.mcause, trapPC, trapIllegal ? 2 : 11);
            end
            if (dut.cpu.mtval != (trapIllegal ? trapInstr : 32'b0)) begin
                $fatal(1, "FAIL: mtval = %h at PC %h, expected %h", dut.cpu.mtval, trapPC, trapIllegal ? trapInstr : 32'b0);
            end
            if (dut.cpu.PC != {dut.cpu.mtvecBase, 2'b00}) begin
                $fatal(1, "FAIL: PC = %h after the trap, expected mtvec = %h", dut.cpu.PC, {dut.cpu.mtvecBase, 2'b00});
            end
            nTrap = nTrap + 1;
            trapSeen = 0;
        end
        if (illegal_test && dut.cpu.state == 3 && dut.cpu.isTrap && !dut.cpu.isEBREAK) begin
            trapIllegal = dut.cpu.isIllegal;
            trapPC = dut.cpu.PC;
            trapInstr = dut.cpu.instr;
            trapSeen = 1;
        end
    end

    initial begin
        wait (halted);
        repeat (10) @(posedge clk);
        if (illegal_test) begin
            if (nIllegal != 20) begin
                $fatal(1, "FAIL: %0d illegal words flagged, expected 20", nIllegal);
            end
            $display("illegal ok: 20 illegal words flagged, no legal instruction flagged");
            if (nTrap != 21) begin
                $fatal(1, "FAIL: %0d traps, expected 21 (20 illegal + 1 ecall)", nTrap);
            end
            if (dut.cpu.RegisterBank[1] != 32'h12345000) begin
                $fatal(1, "FAIL: x1 = %h, expected 12345000 (the illegal mul x1 must not write x1)", dut.cpu.RegisterBank[1]);
            end
            $display("trap ok: 21 traps, mepc/mcause/mtval correct, no side effects");
        end
    end

    // Trap check (Makefile passes +trap)
    // After EBREAK: x1-x4 hold mstatus after MRET and inside the handler, for MIE = 1 and MIE = 0 before the trap
    reg [31:0] expTrap [0:31];
    reg trap_test; // 1 when run with +trap
    initial begin
        trap_test = $test$plusargs("trap");
        for (j = 0; j < 32; j = j + 1) begin
            expTrap[j] = 0;
        end
        expTrap[1] = 32'h00001888; // after MRET: MIE = MPIE = 1
        expTrap[2] = 32'h00001880; // in the handler: MPIE = 1 (old MIE), MIE = 0
        expTrap[3] = 32'h00001880; // after MRET: MIE = 0 (old MPIE), MPIE = 1
        expTrap[4] = 32'h00001800; // in the handler: MPIE = 0, MIE = 0
        expTrap[5] = 32'h00000024; // mepc + 4 of the second ecall (at 0x20)
        expTrap[6] = 32'h00001800; // last mstatus the handler saw
        expTrap[31] = 32'h00000034; // handler address (after the wfi)
    end

    initial begin
        wait (halted);
        repeat (10) @(posedge clk);
        if (trap_test) begin
            for (j = 0; j < 32; j = j + 1) begin
                if (dut.cpu.RegisterBank[j] != expTrap[j]) begin
                    $fatal(1, "FAIL: x%0d = %h, expected %h", j, dut.cpu.RegisterBank[j], expTrap[j]);
                end
            end
            $display("trap ok: MRET returned twice, MIE / MPIE saved and restored");
        end
    end

    // Misaligned check (Makefile passes +misalign)
    // After EBREAK: x10-x21 hold mcause / mtval of the 6 traps, the trapping instructions wrote nothing
    reg [31:0] expMis [0:31];
    reg misalign_test; // 1 when run with +misalign
    initial begin
        misalign_test = $test$plusargs("misalign");
        for (j = 0; j < 32; j = j + 1) begin
            expMis[j] = 0;
        end
        expMis[5] = 32'h00000098; // la x5, data
        expMis[6] = 32'h00000000; // last mcause (the branch)
        expMis[7] = 32'h0000005a; // last mtval (the branch target)
        expMis[8] = 32'h00000058; // last mepc + 4 (branch at 0x54)
        expMis[9] = 32'h00000006; // 6 traps
        expMis[10] = 32'h00000004; expMis[11] = 32'h00000099; // lw at data + 1
        expMis[12] = 32'h00000004; expMis[13] = 32'h0000009b; // lh at data + 3
        expMis[14] = 32'h00000006; expMis[15] = 32'h0000009a; // sw at data + 2
        expMis[16] = 32'h00000006; expMis[17] = 32'h00000099; // sh at data + 1
        expMis[18] = 32'h00000000; expMis[19] = 32'h0000004a; // jalr to 0x44 + 6
        expMis[20] = 32'h00000000; expMis[21] = 32'h0000005a; // beq to 0x54 + 6
        expMis[22] = 32'h12345678; // data unchanged
        // x23 (rd of the trapping jalr) and x24 (rd of the trapping loads) stay 0
        expMis[25] = 32'h00000064; // second auipc x25
        expMis[26] = 32'h0000006c; // jalr x26 at 0x68: return address
        expMis[27] = 32'h00000056; // lb byte 1
        expMis[28] = 32'h00001234; // lhu halfword 1
        expMis[31] = 32'h0000007c; // handler address
    end

    initial begin
        wait (halted);
        repeat (10) @(posedge clk);
        if (misalign_test) begin
            for (j = 0; j < 32; j = j + 1) begin
                if (dut.cpu.RegisterBank[j] != expMis[j]) begin
                    $fatal(1, "FAIL: x%0d = %h, expected %h", j, dut.cpu.RegisterBank[j], expMis[j]);
                end
            end
            $display("misalign ok: 6 misaligned traps, aligned accesses and jumps did not trap");
        end
    end

    // CSR check (Makefile passes +csr)
    // After EBREAK: each register holds the old mscratch value read by one CSR instruction
    reg [31:0] expCsr [0:31];
    reg csr_test; // 1 when run with +csr
    initial begin
        csr_test = $test$plusargs("csr");
        for (j = 0; j < 32; j = j + 1) begin
            expCsr[j] = 0;
        end
        expCsr[1] = 32'h12345678; // li x1, 0x12345678
        expCsr[2] = 32'h12345678; // csrrs x2, mscratch, x0 (read only)
        expCsr[3] = 32'h000000ff; // li x3, 0xff
        expCsr[4] = 32'h12345678; // csrrc x4: old value, then low byte cleared
        expCsr[5] = 32'h12345600; // csrrs x5: old value, then low byte set
        expCsr[6] = 32'h123456ff; // csrrwi x6, 5
        expCsr[7] = 32'h00000005; // csrrsi x7, 8
        expCsr[8] = 32'h0000000d; // csrrci x8, 1
        expCsr[9] = 32'h0000000c; // csrrs x9, mscratch, x0 (read only)
        expCsr[10] = 32'h40000100; // misa: RV32I
        expCsr[11] = 32'hffffffff; // li x11, -1
        expCsr[12] = 32'h40000100; // misa after write: unchanged
        expCsr[13] = 32'h00001888; // mstatus after writing all 1s: MPP, MPIE, MIE
        expCsr[14] = 32'h00001800; // mstatus after writing 0: MPP stays 11
        expCsr[15] = 32'hfffffffc; // mtvec: bits 1:0 are 0
        expCsr[16] = 32'hfffffffc; // mepc: bits 1:0 are 0
        expCsr[17] = 32'hffffffff; // mcause
        expCsr[18] = 32'hffffffff; // mtval
        // x19 (mie) and x20 (mhartid) stay 0
        expCsr[21] = 32'h00000003; // minstret after 3 counted instructions (neither csrw counts)
        expCsr[22] = 32'h00000004; // instret, one instruction later
        // x23 (minstreth) stays 0
        expCsr[24] = 32'h00000004; // mcycle, 4 clocks after being set to 0
        expCsr[25] = 32'h00000009; // cycle, one instruction (5 clocks) later
        // x26 stays 0
        expCsr[27] = 32'h00000005; // time difference between two reads
        expCsr[28] = 32'hffffffff; // mcycleh after writing all 1s
    end

    initial begin
        wait (halted);
        repeat (10) @(posedge clk);
        if (csr_test) begin
            for (j = 0; j < 32; j = j + 1) begin
                if (dut.cpu.RegisterBank[j] != expCsr[j]) begin
                    $fatal(1, "FAIL: x%0d = %h, expected %h", j, dut.cpu.RegisterBank[j], expCsr[j]);
                end
            end
            $display("csr ok: all 32 registers hold the expected values");
        end
    end
endmodule
