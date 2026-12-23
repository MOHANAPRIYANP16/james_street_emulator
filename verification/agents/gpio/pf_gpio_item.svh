`default_nettype wire
// ============================================================================
// pf_gpio_item.svh - GPIO stimulus & protocol peer transaction item
// ============================================================================
`ifndef PF_GPIO_ITEM_SVH
`define PF_GPIO_ITEM_SVH

typedef enum int {
  GPIO_IDLE         = 0,  // ext_drv = 8'hFF (pull-up)
  GPIO_CONST        = 1,  // Drive constant ext_drv
  GPIO_RANDOM       = 2,  // Random toggling for N clocks
  GPIO_UART_RX_SRC  = 3,  // Send 8N1 byte into GPIO1 (with optional framing error)
  GPIO_UART_TX_MON  = 4,  // Verify 8N1 byte on GPIO0
  GPIO_SPI_TARGET   = 5,  // Full-duplex SPI mode-0 target on GPIO[3:0]
  GPIO_I2C_TARGET   = 6,  // Wired-AND I2C target (0x50) on GPIO[1:0]
  GPIO_I2C_STUCK_SCL= 7   // Pull SCL low after OE rises
} pf_gpio_mode_e;

class pf_gpio_item extends uvm_sequence_item;
  rand pf_gpio_mode_e mode;
  rand logic [7:0]    const_val;
  rand int            num_cycles;
  rand int            rand_min_gap;
  rand int            rand_max_gap;

  // Protocol parameters
  rand logic [7:0]    tx_byte;     // Expected DUT TX (UART/SPI/I2C write)
  rand logic [7:0]    rx_byte;     // Driven into DUT RX (UART/SPI/I2C read)
  rand int            bit_period;  // UART clocks/bit (2083/174) or SPI half-period (100/10)
  rand bit            framing_err; // UART RX bad stop bit
  rand bit            i2c_is_read; // I2C direction
  rand int            i2c_reject;  // 0=ACK, 9=addr NACK, 18=data NACK
  rand int            i2c_stretch; // SCL stretch ticks on bit 4
  rand logic [6:0]    i2c_addr;    // Default 7'h50

  // Observed fields
  logic [7:0]         obs_uio_out;
  logic [7:0]         obs_uio_oe;
  logic [7:0]         obs_bus;
  bit                 proto_ok;

  constraint c_def {
    soft mode         == GPIO_IDLE;
    soft const_val    == 8'hFF;
    soft num_cycles   == 100;
    soft rand_min_gap == 1;
    soft rand_max_gap == 10;
    soft i2c_addr     == 7'h50;
    soft framing_err  == 1'b0;
    soft i2c_is_read  == 1'b0;
    soft i2c_reject   == 0;
    soft i2c_stretch  == 0;
  }

  `uvm_object_utils_begin(pf_gpio_item)
    `uvm_field_enum(pf_gpio_mode_e, mode, UVM_ALL_ON)
    `uvm_field_int(const_val,   UVM_ALL_ON | UVM_HEX)
    `uvm_field_int(num_cycles,  UVM_ALL_ON | UVM_DEC)
    `uvm_field_int(tx_byte,     UVM_ALL_ON | UVM_HEX)
    `uvm_field_int(rx_byte,     UVM_ALL_ON | UVM_HEX)
    `uvm_field_int(bit_period,  UVM_ALL_ON | UVM_DEC)
    `uvm_field_int(framing_err, UVM_ALL_ON)
    `uvm_field_int(i2c_is_read, UVM_ALL_ON)
    `uvm_field_int(i2c_reject,  UVM_ALL_ON | UVM_DEC)
    `uvm_field_int(i2c_stretch, UVM_ALL_ON | UVM_DEC)
    `uvm_field_int(i2c_addr,    UVM_ALL_ON | UVM_HEX)
    `uvm_field_int(proto_ok,    UVM_ALL_ON)
  `uvm_object_utils_end

  function new(string name = "pf_gpio_item");
    super.new(name);
  endfunction
endclass

`endif
