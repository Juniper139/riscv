`timescale 1ns / 1ps
// pc module
module pc #(parameter XLEN = 32)
(input wire clk, 
input wire rst,
input wire en,//for holding the value(stall) 
input wire [XLEN-1:0] next_pc, //pc+4 or the target for jump and branch
output reg [XLEN-1:0] pc_out );

always @ (posedge clk or posedge rst) begin 
 if (rst) begin
  pc_out <= {XLEN{1'b0}};
 end
 else begin
  if (en) begin
   pc_out <= next_pc;
   end
  else
   pc_out <= pc_out;//for holding the pc_out value
  end
 end
endmodule


//instruction memory module
module instruction_mem#(parameter XLEN = 32, 
parameter DEPTH = 1024,
parameter ADD_WIDTH =10)//$clog2(DEPTH) if DEPTH is power-of-two
(input wire clk, 
input wire [XLEN-1:0] pc_out,
output reg [31:0] instruction);//32 bits 
// we just need 10 bits and the last 2 bits are 0 so we avoid them 
wire [ADD_WIDTH-1:0]idx = pc_out[ADD_WIDTH+1:2];//wire because its driven by something
// 32 bit 1024 instructions
reg [31:0]mem[0:DEPTH-1];//reg because it stores value

initial begin
   $readmemh("prog.hex",mem);
 end 
//sequential reading, instruction given after each clock cycle
always @ (*) begin
 instruction <= mem[idx];
end 
endmodule  

//register file module
module regfile #(parameter XLEN = 32)
(input wire clk,
input wire rst, 
input wire we,//write enable, if the data should be written back 
input wire [4:0]rd,
input wire [XLEN-1:0]wd,//the data to be written
input wire [4:0] rs1,
input wire [4:0] rs2,
output reg [XLEN-1:0] rd1,//data from reg[rs1]
output reg [XLEN-1:0] rd2);//data from reg[rs2]

reg [XLEN-1:0]regs[31:0]; //32, 32 bit registers 
integer i; 
initial begin //for synthesis initial block is ignored
 for (i=0;i<32;i=i+1)
  regs[i] = {XLEN{1'b0}};
 rd1 = {XLEN{1'b0}};
 rd2 = {XLEN{1'b0}};
end

always @(posedge clk) begin
 if (rst) begin
  for (i=0;i<32;i=i+1)
  regs[i] <= {XLEN{1'b0}};
 rd1 <= {XLEN{1'b0}};
 rd2 <= {XLEN{1'b0}};
  end
 else begin
  //synchronous write  
  if (we && (rd != 5'd0))begin// rd != 0, you cant write to x0 
   regs[rd] <= wd;
  
  end 
 regs[0] <= {XLEN{1'b0}};
 // if the source register is also the destination register 
  if (we && (rd == rs1) && (rd != 5'd0)) 
   rd1 <= wd;
  else
   rd1 <= regs[rs1];
  if (we && (rd == rs2) && (rd != 5'd0)) 
   rd2 <= wd;
  else
   rd2 <= regs[rs2];
 end
end
 
endmodule

//alu control module
module alu_ctrl(
input wire [6:0]opcode,
input wire [2:0]funct3,
input wire [6:0]funct7,
output reg [3:0]alu_ctrl
);
//diff representations of alu operations =, hex because it needs to be compact ang goes upto A(10)
parameter ALU_ADD  = 4'h0;//arithmetic add
parameter ALU_SUB  = 4'h1;//arithemetic subtract
parameter ALU_AND  = 4'h2;//bitwise and
parameter ALU_OR   = 4'h3;//bitwise or
parameter ALU_XOR  = 4'h4;//bitwise xor
parameter ALU_SLL  = 4'h5;//logical shift left(multiply by 2) eg:0011 becomes 0110
parameter ALU_SRL  = 4'h6;//logical shift right eg: 1010 becomes 0101(numbers treated as unsigned)
parameter ALU_SRA  = 4'h7;//arithmetic shift right(preserves sign bit)eg 1100(-ve 2s comp) becomes 1110
parameter ALU_SLT  = 4'h8;//set less than (set o/p to 1 if first input is lesser than second input for signed numbers)
parameter ALU_SLTU = 4'h9;//set less than unsigned
parameter ALU_LUI  = 4'hA;//load upper immediate(loading an immediate value shifted left by 12 bits into a register)
 
//opcodes for types of operations, also binary beause of specific bit patterns 
parameter OP_R     = 7'b0110011;
parameter OP_I     = 7'b0010011;// immediate arithmetic
parameter OP_LOAD  = 7'b0000011;// LB, LH, LW - load byte/halfword/word
parameter OP_STORE = 7'b0100011;//SB, SH, SW - store byte/halfword/word
parameter OP_BRANCH= 7'b1100011;// BEQ, BNE - branch if equal/not equal
parameter OP_JAL   = 7'b1101111;//jump and link
parameter OP_JALR  = 7'b1100111;//jump and link register
parameter OP_LUI   = 7'b0110111;//Load Upper Immediate (U-type)(Used to load a 20-bit immediate value into the upper 20 bits of a register; lower 12 bits set to zero)
parameter OP_AUIPC = 7'b0010111;//Add Upper Immediate to PC (U-type)( compute the address by adding a 20-bit immediate value (shifted left) to the current(PC)
   
always @(*)begin
 alu_ctrl = ALU_ADD; //default value 
 case(opcode)
  OP_R: begin
    case (funct3)
                    3'b000: alu_ctrl = (funct7 == 7'b0100000) ? ALU_SUB : ALU_ADD;
                    3'b111: alu_ctrl = ALU_AND;
                    3'b110: alu_ctrl = ALU_OR;
                    3'b100: alu_ctrl = ALU_XOR;
                    3'b001: alu_ctrl = ALU_SLL;
                    3'b101: alu_ctrl = (funct7 == 7'b0100000) ? ALU_SRA : ALU_SRL;
                    3'b010: alu_ctrl = ALU_SLT;
                    3'b011: alu_ctrl = ALU_SLTU;
                    default: alu_ctrl = ALU_ADD;
                endcase
            end   
  OP_I: begin
                // I-type arithmetic/logical (ADDI, ANDI, ORI, XORI, SLLI, SRLI/SRAI, SLTI, SLTIU)
    case (funct3)
                    3'b000: alu_ctrl = ALU_ADD;  // ADDI
                    3'b111: alu_ctrl = ALU_AND;  // ANDI
                    3'b110: alu_ctrl = ALU_OR;   // ORI
                    3'b100: alu_ctrl = ALU_XOR;  // XORI
                    3'b001: alu_ctrl = ALU_SLL;  // SLLI
                    3'b101: alu_ctrl = (funct7 == 7'b0100000) ? ALU_SRA : ALU_SRL; // SRAI/SRLI
                    3'b010: alu_ctrl = ALU_SLT;  // SLTI
                    3'b011: alu_ctrl = ALU_SLTU; // SLTIU
                    default: alu_ctrl = ALU_ADD;
                endcase
            end 
  OP_LOAD, OP_STORE, OP_JALR, OP_JAL, OP_AUIPC: begin
                // Address calculation uses ADD (base + imm)
                alu_ctrl = ALU_ADD;
            end
  OP_BRANCH: begin
                // Use SUB (compare) or ALU can perform comparisons based on result
                alu_ctrl = ALU_SUB;//for eg: if BEQ x1, x2, offset, then its done by x1 - x2
            end
   OP_LUI: begin
                // LUI handled specially; set LUI code
                alu_ctrl = ALU_LUI;
            end

            default: alu_ctrl = ALU_ADD;
        endcase
    end
endmodule

//decoder module 
module decoder(
input wire [31:0] instruction,
output wire [6:0]  opcode,
output wire [2:0]  funct3,
output wire [6:0]  funct7,
output wire [4:0]  rs1,
output wire [4:0]  rs2,
output wire [4:0]  rd,

 // control outputs (combinational)
output reg         alu_src,    // 0 = rs2, 1 = imm
output wire [3:0]  alu_ctrl,   // connected from alu_ctrl module
output reg         mem_read,
output reg         mem_write,
output reg  [1:0]  mem_size,   // 00=byte,01=half,10=word
output reg         mem_signed, // sign-extend load
output reg         reg_write,  // enable write-back to RF
output reg  [1:0]  wb_sel,     // 00=ALU, 01=MEM, 10=PC+4
output reg         branch,     // set for branch instructions
output wire [2:0]  branch_type,// funct3: BEQ/BNE/BLT/...
output reg         jal,        // JAL flag
output reg         jalr,       // JALR flag
output reg         is_lui,     // LUI
output reg         is_auipc);    // AUIPC

//split the instruction
assign opcode = instruction[6:0];
assign rd     = instruction[11:7];
assign funct3 = instruction[14:12];
assign rs1    = instruction[19:15];
assign rs2    = instruction[24:20];
assign funct7 = instruction[31:25];

assign branch_type = funct3;
//instantiating alu control module
alu_ctrl u_alu_ctrl (
        .opcode(opcode),
        .funct3(funct3),
        .funct7(funct7),
        .alu_ctrl(alu_ctrl)
    );
parameter OP_R     = 7'b0110011;
parameter OP_I     = 7'b0010011;// immediate arithmetic
parameter OP_LOAD  = 7'b0000011;// LB, LH, LW - load byte/halfword/word
parameter OP_STORE = 7'b0100011;//SB, SH, SW - store byte/halfword/word
parameter OP_BRANCH= 7'b1100011;// BEQ, BNE - branch if equal/not equal
parameter OP_JAL   = 7'b1101111;//jump and link
parameter OP_JALR  = 7'b1100111;//jump and link register
parameter OP_LUI   = 7'b0110111;//Load Upper Immediate (U-type)(Used to load a 20-bit immediate value into the upper 20 bits of a register; lower 12 bits set to zero)
parameter OP_AUIPC = 7'b0010111;//Add Upper Immediate to PC (U-type)( compute the address by adding a 20-bit immediate value (shifted left) to the current(PC)
parameter OP_SYSTEM= 7'b1110011;//not mandatory

always @ (*)begin
 //default values of the outputs
  alu_src    = 1'b0;
  mem_read   = 1'b0;
  mem_write  = 1'b0;
  mem_size   = 2'b10; // word by default
  mem_signed = 1'b1;
  reg_write  = 1'b0;
  wb_sel     = 2'b00; // ALU
  branch     = 1'b0;
  jal        = 1'b0;
  jalr       = 1'b0;
  is_lui     = 1'b0;
  is_auipc   = 1'b0;  
  
 case (opcode)
            OP_R: begin
                alu_src   = 1'b0;    // rs2
                reg_write = 1'b1;
                wb_sel    = 2'b00;   // ALU
            end

            OP_I: begin
                // arithmetic immediate (ADDI, ANDI, ORI...); also includes shift immediates
                alu_src   = 1'b1;    // immediate
                reg_write = 1'b1;
                wb_sel    = 2'b00;   // ALU
            end

            OP_LOAD: begin
                alu_src   = 1'b1;    // base + imm
                mem_read  = 1'b1;
                reg_write = 1'b1;
                wb_sel    = 2'b01;   // MEM
                // load width & sign determined by funct3
                case (funct3) //mem_signed=1 treats it as signed numbers and sign extends it by copying the msb till it fills 32, and when it is 0, fill till 32 using 0
                              //mem_size 00 byte 01 halfword 10 word
                    3'b000: begin mem_size = 2'b00; mem_signed = 1'b1; end // LB
                    3'b001: begin mem_size = 2'b01; mem_signed = 1'b1; end // LH
                    3'b010: begin mem_size = 2'b10; mem_signed = 1'b1; end // LW
                    3'b100: begin mem_size = 2'b00; mem_signed = 1'b0; end // LBU
                    3'b101: begin mem_size = 2'b01; mem_signed = 1'b0; end // LHU
                    default: begin mem_size = 2'b10; mem_signed = 1'b1; end
                endcase
            end

            OP_STORE: begin
                alu_src   = 1'b1;    // base + imm
                mem_write = 1'b1;
                reg_write = 1'b0;
                // store width by funct3
                case (funct3)
                    3'b000: mem_size = 2'b00; // SB, byte
                    3'b001: mem_size = 2'b01; // SH, halfword
                    3'b010: mem_size = 2'b10; // SW, word
                    default: mem_size = 2'b10;
                endcase
            end

            OP_BRANCH: begin
                alu_src = 1'b0;      // compare rs1 vs rs2
                branch  = 1'b1;
                // ALU op set in alu_ctrl (SUB) to compute zero flag or sign result
                // branch decision uses branch_type (funct3)
            end

            OP_JAL: begin
                jal       = 1'b1;
                reg_write = 1'b1;
                wb_sel    = 2'b10; // PC+4
            end

            OP_JALR: begin
                jalr      = 1'b1;
                reg_write = 1'b1;
                wb_sel    = 2'b10; // PC+4
                alu_src   = 1'b1;  // address compute uses rs1 + imm (handled by top-level)
            end

            OP_LUI: begin
                is_lui    = 1'b1;
                reg_write = 1'b1;
                // LUI handled by ALU/LUI special (alu_ctrl = LUI) or by top combining imm << 12
                wb_sel    = 2'b00;
            end

            OP_AUIPC: begin
                is_auipc  = 1'b1;
                reg_write = 1'b1;
                alu_src   = 1'b1; // top-level should use PC as rs1 and imm as immediate
                wb_sel    = 2'b00;
            end

            default: begin
                // system or unsupported: keep defaults (no memory/reg writes)
            end
        endcase
    end

endmodule

//immediate generator module
module imm_gen#(parameter XLEN = 32)(input wire [31:0]instruction,
output wire [XLEN-1:0] imm_i, //for i type (12 bit sign extend)
output wire [XLEN-1:0] imm_s, //for s type (12 bit sign extend)
output wire [XLEN-1:0] imm_b, //for b type (13 bit sign extend, already <<1)
output wire [XLEN-1:0] imm_u, //for u type (12 bit sign extend)
output wire [XLEN-1:0] imm_j, //for i type (12 bit sign extended)
output reg [XLEN-1:0] imm_out); //for i type (12 bit sign extended)

// without sign extention
    wire [11:0]  imm_i_field = instruction[31:20];
    wire [11:0]  imm_s_field = {instruction[31:25], instruction[11:7]};
   //for b type,bit0 = 0 (LSB zero for branch alignment)
    wire [12:0]  imm_b_field = {instruction[31], instruction[7], instruction[30:25], instruction[11:8], 1'b0};
    // U-type upper 20 bits
    wire [19:0]  imm_u_field = instruction[31:12];
    // J-type assembled (20..0) with bit0 = 0 (LSB zero for jump alignment)
    wire [20:0]  imm_j_field = {instruction[31], instruction[19:12], instruction[20], instruction[30:21], 1'b0};

 //sign-extend 
    assign imm_i = {{(XLEN-12){imm_i_field[11]}}, imm_i_field};
    assign imm_s = {{(XLEN-12){imm_s_field[11]}}, imm_s_field};
    assign imm_b = {{(XLEN-13){imm_b_field[12]}}, imm_b_field};
    assign imm_u = {imm_u_field,12'b0};
    assign imm_j = {{(XLEN-21){imm_j_field[20]}}, imm_j_field};

// --- opcode constants for selection (RV32I) ---
    parameter OP_R      = 7'b0110011;
    parameter OP_I      = 7'b0010011;
    parameter OP_LOAD   = 7'b0000011;
    parameter OP_STORE  = 7'b0100011;
    parameter OP_BRANCH = 7'b1100011;
    parameter OP_JAL    = 7'b1101111;
    parameter OP_JALR   = 7'b1100111;
    parameter OP_LUI    = 7'b0110111;
    parameter OP_AUIPC  = 7'b0010111;
  
 always @(*) begin
   case (instruction[6:0])//opcode
     OP_I, OP_LOAD, OP_JALR: imm_out = imm_i;   // I-type immediates (including loads and JALR)
            OP_STORE:              imm_out = imm_s;   // S-type (store offset)
            OP_BRANCH:             imm_out = imm_b;   // B-type (branch offset)
            OP_LUI:                imm_out = imm_u;   // U-type LUI (upper immediate)
            OP_AUIPC:              imm_out = imm_u;   // U-type AUIPC (upper immediate)
            OP_JAL:                imm_out = imm_j;   // J-type (JAL)
            default:               imm_out = {{XLEN{1'b0}}}; // default 0
        endcase
       end
endmodule


//op a is the first operand from the register file, rs1 and op_b is the second operand, rs2 or imm
module alu #(parameter XLEN= 32)(
input wire [XLEN-1:0]op_a,//from reg file, rs1
input wire [XLEN-1:0]op_b,//from reg file or immediate, rs2 or imm
input wire [3:0]alu_ctrl,//from alu control module 
output reg [XLEN-1:0]alu_result,
output wire zero); //used for branch instructions

parameter ALU_ADD  = 4'h0;//arithmetic add
parameter ALU_SUB  = 4'h1;//arithemetic subtract
parameter ALU_AND  = 4'h2;//bitwise and
parameter ALU_OR   = 4'h3;//bitwise or
parameter ALU_XOR  = 4'h4;//bitwise xor
parameter ALU_SLL  = 4'h5;//logical shift left(multiply by 2) eg:0011 becomes 0110
parameter ALU_SRL  = 4'h6;//logical shift right eg: 1010 becomes 0101(numbers treated as unsigned)
parameter ALU_SRA  = 4'h7;//arithmetic shift right(preserves sign bit)eg 1100(-ve 2s comp) becomes 1110
parameter ALU_SLT  = 4'h8;//set less than (set o/p to 1 if first input is lesser than second input for signed numbers)
parameter ALU_SLTU = 4'h9;//set less than unsigned
parameter ALU_LUI  = 4'hA;//load upper immediate(loading an immediate value shifted left by 12 bits into a register)
 
always @(*) begin
 case(alu_ctrl)
  ALU_ADD: alu_result = op_a + op_b;
  ALU_SUB: alu_result = op_a - op_b;
  ALU_AND: alu_result = op_a & op_b;
  ALU_OR:  alu_result = op_a | op_b;
  ALU_XOR: alu_result = op_a ^ op_b;
  
  ALU_SLL: alu_result = op_a << op_b[4:0];
  ALU_SRL: alu_result = op_a >> op_b[4:0];
  ALU_SRA: alu_result = $signed(op_a) >>> op_b[4:0];
  
   ALU_SLT:  alu_result = ($signed(op_a) < $signed(op_b)) ? 32'd1 : 32'd0;
            ALU_SLTU: alu_result = (op_a < op_b) ? 32'd1 : 32'd0;

            ALU_LUI:  alu_result = op_b;   // imm already shifted left

            default:  alu_result = {XLEN{1'b0}};
  endcase 
  end
//zeroflag
assign zero = (alu_result == {XLEN{1'b0}});
endmodule

//data memory module
module data_mem #(parameter XLEN = 32, parameter DEPTH = 1024)
(input wire clk,input wire accel_done,input wire[31:0] accel_out,
input wire mem_read, //from control unit 
input wire mem_write, // from control unit
input wire [XLEN-1:0] addr,//from ALU result
input wire [XLEN-1:0] write_data, //rs2
output reg [XLEN-1:0] read_data,output reg accel_start,
output reg[31:0] accel_in);

//memory array of 32 bit words or 4 bytes

reg [XLEN-1:0] mem [0:DEPTH -1];
//fixed addresses i chose 
parameter ACCEL_CTRL   = 32'h80000000; // cpu sends commands
parameter ACCEL_STATUS = 32'h80000004; // hardware replies 
parameter ACCEL_IN = 32'h80000008; // input 
parameter ACCEL_OUT = 32'h8000000C; // putput


//mem is word addressable and addr is byte addressable
// address is byte address divided by 4
wire [9:0]word_addr;
assign word_addr = addr[11:2];

//write synchronous
always @(posedge clk) begin
 if (mem_write) begin
  if (addr == ACCEL_CTRL)begin
   accel_start <= write_data[0]; //start signal
  end 
  else if (addr == ACCEL_IN) 
  accel_in <= write_data;
  else begin
   mem[word_addr] <= write_data;
   end
  end
 end
  
//read synchronous  
always @(posedge clk) begin
 if (mem_read) begin 
  if (addr == ACCEL_STATUS)begin 
   read_data <= {31'b0,accel_done};
   end
   else if (addr == ACCEL_OUT)
        read_data <= accel_out;
  else begin
   read_data <= mem[word_addr];
   end
  end
 end
 endmodule
  
//write back mux

module writeback_mux #(parameter XLEN = 32)
(input wire [XLEN-1:0]alu_result, //ALU
 input wire [XLEN-1:0]read_data, //from data memory
 input wire [XLEN-1:0]pc_plus4, //pc+4
 input wire [1:0]wb_sel, //from control unit
 output reg [XLEN-1:0]wb_data); //to register file 
 
 always @(*) begin
 case(wb_sel)
   2'b00: wb_data = alu_result;
            2'b01: wb_data = read_data;
            2'b10: wb_data = pc_plus4;
            default: wb_data = {XLEN{1'b0}};
        endcase
    end

endmodule

//accelerator module 3 state fsm

module accelerator (input clk, input start, input [31:0]in,
output reg done, output reg [31:0] out );

reg [1:0] state = 0;
always @ (posedge clk) begin
 case (state)
  0: begin 
  done <= 0;
  if (start) state <=1;
  end
  
  1: begin 
  out <= in * in;
  state <= 2;
  end 
  
  2: begin 
  done<= 1;
  state <= 0;
  end
 endcase
end

endmodule
   
module riscv_top #(parameter XLEN = 32)(input wire clk, input wire rst);
//PC WIRES 
wire [XLEN-1:0]pc_out;
wire [XLEN-1:0]pc_next;
wire [XLEN-1:0]pc_plus4;
assign pc_plus4 = pc_out + 32'd4;

//accelerator 
wire accel_start;
wire [31:0] accel_input;
wire accel_done;
wire [31:0] accel_output;

//INSTRUCTION FETCH 
wire [31:0] instruction;

pc u_pc (.clk(clk),.rst(rst),.en(1'b1),.next_pc(pc_next),.pc_out(pc_out));

instruction_mem u_imem(.clk(clk),.pc_out(pc_out),.instruction(instruction));

//DECODE 

wire [6:0] opcode;
wire [2:0] funct3;
wire [6:0] funct7;
wire [4:0] rs1,rs2,rd;

wire alu_src;
wire [3:0] alu_ctrl;
wire mem_read,mem_write;
wire [1:0]mem_size;
wire reg_write;
wire[1:0]wb_sel;
wire branch;
wire [2:0]branch_type;
wire jal, jalr;
wire is_lui, is_auipc;
wire mem_signed;

decoder u_decoder (
.instruction(instruction),
.opcode(opcode),
.funct3(funct3),
.funct7(funct7),
.rs1(rs1),
.rs2(rs2),
.rd(rd),
.alu_src(alu_src),
.alu_ctrl(alu_ctrl),
.mem_read(mem_read),
.mem_write(mem_write),
.mem_size(mem_size),
.mem_signed(mem_signed),
.reg_write(reg_write),
.wb_sel(wb_sel),
.branch(branch),
.branch_type(branch_type),
.jal(jal),
.jalr(jalr),
.is_lui(is_lui),
.is_auipc(is_auipc));

//REGISTER FILE 

wire [XLEN-1:0] rd1, rd2;
wire [XLEN-1:0] wb_data;

regfile u_regfile(
.clk(clk),
.rst(rst),
.we(reg_write),
.rd(rd),
.wd(wb_data),
.rs1(rs1),
.rs2(rs2),
.rd1(rd1),
.rd2(rd2));

//IMMEDIATE GENERATOR 

wire [XLEN-1:0] imm_out;

imm_gen u_immgen(
.instruction(instruction),
.imm_i(),
.imm_s(),
.imm_b(),
.imm_j(),
.imm_u(),
.imm_out(imm_out));

//  ALU OPERAND SELECTION 

wire [XLEN-1:0] alu_result;
wire zero;
wire [XLEN-1:0] alu_op_a;
wire [XLEN-1:0] alu_op_b;
assign alu_op_a = is_auipc ? pc_out : rd1;
assign alu_op_b = alu_src  ? imm_out : rd2;


alu u_alu(
.op_a(alu_op_a),
 .op_b(alu_op_b),
 .alu_ctrl(alu_ctrl),
 .alu_result(alu_result),
 .zero(zero));
 
 //DATA MEMORY 
 
 wire [XLEN - 1:0]mem_read_data;
 
data_mem u_dmem (
        .clk(clk),
        .mem_read(mem_read),
        .mem_write(mem_write),
        .addr(alu_result),
        .write_data(rd2),
        .read_data(mem_read_data),
        .accel_done(accel_done),
        .accel_out(accel_output),
        .accel_start(accel_start),
        .accel_in(accel_input)
);
   


//WRITEBACK 

 writeback_mux u_wb (
        .alu_result(alu_result),
        .read_data(mem_read_data),
        .pc_plus4(pc_plus4),
        .wb_sel(wb_sel),
        .wb_data(wb_data)
    );

    // =====================
    // Branch & Jump logic
    // =====================
    reg take_branch;

    always @(*) begin
        take_branch = 1'b0;
        if (branch) begin
            case (branch_type)
                3'b000: take_branch = zero;                       // BEQ
                3'b001: take_branch = ~zero;                      // BNE
                3'b100: take_branch = ($signed(rd1) < $signed(rd2)); // BLT
                3'b101: take_branch = ($signed(rd1) >= $signed(rd2));// BGE
                3'b110: take_branch = (rd1 < rd2);                // BLTU
                3'b111: take_branch = (rd1 >= rd2);               // BGEU
                default: take_branch = 1'b0;
            endcase
        end
    end

    // =====================
    // Next PC logic
    // =====================
    assign pc_next =
        jal  ? (pc_out + imm_out) :
        jalr ? ((rd1 + imm_out) & ~32'd1) :
        take_branch ? (pc_out + imm_out) :
        pc_plus4;
        
accelerator acc (
    .clk(clk),
    .start(accel_start),
    .in(accel_input),
    .done(accel_done),
    .out(accel_output)
);

endmodule







    


  