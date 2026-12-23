`default_nettype wire
// ============================================================================
// pf_types.svh - Shared ISA/host constants, enums, and helpers
// ============================================================================
`ifndef PF_TYPES_SVH
`define PF_TYPES_SVH

typedef enum logic [3:0] {
  OP_NOP      = 4'h0,
  OP_SET_OUT  = 4'h1,
  OP_SET_OE   = 4'h2,
  OP_SET_OD   = 4'h3,
  OP_WAIT     = 4'h4,
  OP_MOVI     = 4'h5,
  OP_SHOUT    = 4'h6,
  OP_SHIN     = 4'h7,
  OP_SAMPLE   = 4'h8,
  OP_DJNZ     = 4'h9,
  OP_JMP      = 4'hA,
  OP_BR_PIN   = 4'hB,
  OP_WAIT_PIN = 4'hC,
  OP_OUTREG   = 4'hD,
  OP_HALT     = 4'hE,
  OP_TRAP     = 4'hF
} pf_op_e;

// Host command bytes
localparam logic [7:0] CMD_WRITE_INS = 8'h10;
localparam logic [7:0] CMD_WRITE_REG = 8'h11;
localparam logic [7:0] CMD_READ_REG  = 8'h12;
localparam logic [7:0] CMD_STATUS    = 8'h13;
localparam logic [7:0] CMD_START     = 8'h20;
localparam logic [7:0] CMD_ABORT     = 8'h21;
localparam logic [7:0] CMD_CLEAR     = 8'h22;
localparam logic [7:0] CMD_INVAL     = 8'h23;

// Fault codes
localparam logic [7:0] FLT_OK       = 8'h00;
localparam logic [7:0] FLT_INVALID  = 8'h01;
localparam logic [7:0] FLT_ILLEGAL  = 8'h02;
localparam logic [7:0] FLT_TIMEOUT  = 8'h03;
localparam logic [7:0] FLT_ABORT    = 8'h04;
localparam logic [7:0] FLT_OVERFLOW = 8'h05;
localparam logic [7:0] FLT_USER     = 8'h80;

// Status flag bit positions
localparam int FLG_BUSY_BIT  = 0;
localparam int FLG_DONE_BIT  = 1;
localparam int FLG_FAULT_BIT = 2;
localparam int FLG_ERR_BIT   = 3;
localparam int FLG_READY_BIT = 4;

// Helper to classify 8-bit values for coverage
typedef enum int {
  DATA_00     = 0,
  DATA_FF     = 1,
  DATA_55     = 2,
  DATA_AA     = 3,
  DATA_ONEHOT = 4,
  DATA_OTHER  = 5
} pf_data_cls_e;

function automatic pf_data_cls_e classify_byte(input logic [7:0] b);
  if (b == 8'h00)      return DATA_00;
  else if (b == 8'hFF) return DATA_FF;
  else if (b == 8'h55) return DATA_55;
  else if (b == 8'hAA) return DATA_AA;
  else if ($onehot(b)) return DATA_ONEHOT;
  else                 return DATA_OTHER;
endfunction

// Helper to compute illegal encoding (per spec section 5)
function automatic bit is_illegal_insn(input logic [31:0] ins);
  logic [3:0] op = ins[31:28];
  case (op)
    OP_NOP, OP_HALT:                   return (|ins[27:0]);
    OP_SET_OUT, OP_SET_OE, OP_SET_OD:  return (|ins[27:16]);
    OP_WAIT:                           return (|ins[27:24]) || (ins[23:0] == 24'd0);
    OP_MOVI, OP_OUTREG:                return (|ins[24:8]);
    OP_SHOUT, OP_SHIN:                 return (|ins[20:0]);
    OP_SAMPLE:                         return (|ins[24:0]);
    OP_DJNZ:                           return (|ins[24:6]);
    OP_JMP:                            return (|ins[27:6]);
    OP_BR_PIN:                         return (|ins[23:6]);
    OP_WAIT_PIN:                       return (ins[23:0] == 24'd0);
    OP_TRAP:                           return (|ins[27:7]);
    default:                           return 1'b1;
  endcase
endfunction

// Helper to read exact bit length expected for a known command
function automatic int expected_cmd_len(input logic [7:0] cmd);
  case (cmd)
    CMD_WRITE_INS: return 48;
    CMD_WRITE_REG: return 24;
    CMD_READ_REG:  return 24;
    CMD_STATUS:    return 32;
    CMD_START:     return 16;
    CMD_ABORT:     return 8;
    CMD_CLEAR:     return 8;
    CMD_INVAL:     return 8;
    default:       return -1;
  endcase
endfunction

`endif
