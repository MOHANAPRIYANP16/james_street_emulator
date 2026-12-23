`ifndef PROTOCOLFORGE_ISA
`define PROTOCOLFORGE_ISA
`define PF_NOP 4'h0
`define PF_SET_OUT 4'h1
`define PF_SET_OE 4'h2
`define PF_SET_OD 4'h3
`define PF_WAIT 4'h4
`define PF_MOVI 4'h5
`define PF_SHOUT 4'h6
`define PF_SHIN 4'h7
`define PF_SAMPLE 4'h8
`define PF_DJNZ 4'h9
`define PF_JMP 4'ha
`define PF_BR_PIN 4'hb
`define PF_WAIT_PIN 4'hc
`define PF_OUTREG 4'hd
`define PF_HALT 4'he
`define PF_TRAP 4'hf
`define PF_OK 8'h00
`define PF_INVALID 8'h01
`define PF_ILLEGAL 8'h02
`define PF_TIMEOUT 8'h03
`define PF_ABORT 8'h04
`define PF_OVERFLOW 8'h05
`define PF_USER 8'h80
`define PF_BUSY_BIT 0
`define PF_DONE_BIT 1
`define PF_FAULT_BIT 2
`define PF_ERROR_BIT 3
`define PF_READY_BIT 4
`endif
