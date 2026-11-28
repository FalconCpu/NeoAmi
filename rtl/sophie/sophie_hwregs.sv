`timescale 1ns / 1ps

// Module for the hardware registers
//
// This creates a 64kb block sitting at address 0xE0000000 in the CPU address space.
//
// ADDRESS   REGISTER       R/W  DESCRIPTION
// E0000000  SEVEN_SEG      R/W  6 digit hexadecimal seven segment display
// E0000004  LEDR           R/W  10 LEDs
// E0000008  SW             R    10 Switches
// E000000C  KEY            R    4 Push buttons
// E0000010  UART_TX        R/W  Write = byte of data to transmit, read = number of slots free in fifo
// E0000014  UART_RX        R    1 byte of data from the uart, -1 if no data
// E0000018  MOUSE_X        R    Mouse X coordinate
// E000001C  MOUSE_Y        R    Mouse Y coordinate
// E0000020  MOUSE_BUTTONS  R    Mouse buttons (bit 0 = left, bit 1 = right, bit 2 = middle)
// E0000024  KEYBOARD       R    Keyboard data (-1 if no data)
// E0000028  TIMER          RW   Timer, count in milliseconds
// E000002C  I2C_OUT        W    I2C Data to send (24 bits). Reads 0=Ready, 1=Busy, 2=Error
// E0000030  SIMULATION     R    Reads as 1 in simulation, 0 in hardware
// E0000034  OVERFLOW       R    bit 0 = uart tx fifo overflow, bit 1 = uart rx fifo overflow, bit 2 = keyboard fifo overflow
// E0000038  VGA_YPOS       R    Current Y position of the rasterizer. Reads negative values during the vertical blanking period. This is for debug only.
// E000003C  VGA_OBJ_LIST   R/W  Base address of the object list for the VGA rasterizer
// E0000040  VGA_OBJ_NUM_FIXED  R/W  Number of fixed objects in the VGA object list
// E0000044  SD_CARD_CTRL   W    0: Assert CS for SD card, 1: Deassert CS
//                               1: Fast clock speed
// E0000048  SD_CARD_CMD_HI   W  Upper 16 bits of the SD card command
// E000004C  SD_CARD_CMD_LO R/W  Lower 32 bits of the SD card command - reads as -1 once the command has been accepted
// E0000050  SD_CARD_RX       R  Data received from the SD card over SPI - reads as -1 if no data is available
// E0000054  COPPERLIST_ADDR  R/W  Base address of the copper list for the VGA rasterizer
// E0000058  BLITTER_CMD      W    Sends a command to the blitter
//                            R    Reads the number of slots free in the blitter command fifo
// E000005C  USB_TX           W    Write a byte to the USB transmit FIFO
// E0000060  USB_RX           R    Read a byte from the USB receive FIFO, -1 if no data available
// E0000400  AUDIO            R/W  16 audio channels - 16 registers per channel
// E00007FC  AUDIO            R/W  Last register of the audio block

// verilator lint_off PINCONNECTEMPTY


module sophie_hwregs (
    input  logic clock,
    input  logic usb_clock,                 // 96MHz USB clock
    input  logic reset,

    // Connection to the CPU bus
    input  logic        aux_hwregs_req,     // Request a read or write
    input  logic        aux_hwregs_write,   // 1 = write, 0 = read
    input  logic [15:0] aux_hwregs_addr,    // Address of data to read/write
    input  logic [3:0]  aux_hwregs_strb,    // For a write, which bytes to write.
    input  logic [31:0] aux_hwregs_wdata,   // Data to write
    output logic [31:0] aux_hwregs_rdata,   // Data read from memory

    // Connections to the chip pins
    input  logic [9:0]  ypos,
    output logic [6:0]	HEX0,
	output logic [6:0]	HEX1,
	output logic [6:0]	HEX2,
	output logic [6:0]	HEX3,
	output logic [6:0]	HEX4,
	output logic [6:0]	HEX5,
	input  logic [3:0]	KEY,
	output logic [9:0]	LEDR,
    input  logic [9:0]  SW,
    output logic        UART_TX,
    input  logic        UART_RX,
    inout               PS2_CLK,
    inout               PS2_DAT,
    inout               PS2_CLK2,
    inout               PS2_DAT2,
    inout               SDA,
    output              SCL,
    output              SD_CS,
    output              SD_SCLK,
    output              SD_MOSI,
    input               SD_MISO,

    output logic        usb_out_p,
    output logic        usb_out_n,
    output logic        usb_out_en,
    input  logic        usb_in_p,
    input  logic        usb_in_n,

    output logic [31:0] blitter_cmd,
    output logic        blitter_cmd_valid,
    input  logic [7:0]  blitter_free,

    output logic [9:0]  mouse_x,
    output logic [9:0]  mouse_y,
    output logic [25:0] vga_obj_list,
    output logic [7:0]  vga_obj_num_fixed,
    output logic [25:0] copperlist_addr,
    input  logic [31:0] cpu_pc             // Current CPU PC (for capture on seven seg)
);

logic [23:0] seven_seg;
logic [7:0]  fifo_tx_data;
logic        fifo_tx_complete;
logic        fifo_tx_not_empty;
logic [9:0] fifo_tx_slots_free;
logic [7:0]  fifo_rx_data;
logic        fifo_rx_not_empty;
logic [7:0]  uart_rx_data;
logic        uart_rx_complete;
logic [31:0] timer;
logic [2:0]  mouse_buttons;

logic [7:0]  keyboard_code;
logic        keyboard_strobe;
logic [7:0]  key_read_data;
logic        key_read_valid;
logic        i2c_busy;
logic        i2c_ack_error;
logic        i2c_start;
logic [23:0] i2c_data;
logic [17:0] milli_counter;

logic [23:0] captured_pc;
logic        prev_key0;
logic [2:0]  fifo_overflow, latched_fifo_overflow;

logic        sdcard_enable;
logic        sdcard_clk_fast;
logic [47:0] sdcard_cmd;
logic        sdcard_cmd_ack;
logic        sdcard_rx_valid;
logic [7:0]  sdcard_rx;
logic [31:0] sdcard_rx_data;

logic        usb_tx_strobe;    // Indicate we have consumed a byte of transmit data
logic        usb_tx_empty;     // Transmit data valid
logic [8:0]  usb_tx_data;      // Transmit data
logic        usb_rx_strobe;   // Receive data valid
logic [8:0]  usb_rx_data;      // Receive data

logic        usb_fifo_tx_strobe;   // Indicate we have consumed a byte of transmit data
logic [8:0]  usb_fifo_tx_data;     // Transmit data
logic        usb_fifo_rx_strobe;   // Receive data valid
logic        usb_fifo_rx_empty;   // Receive FIFO empty indicator
logic [8:0]  usb_fifo_rx_data;     // Receive data



always_ff @(posedge clock) begin
    aux_hwregs_rdata <= 32'b0;
    i2c_start <= 1'b0;
    blitter_cmd_valid <= 1'b0;
    usb_fifo_tx_strobe <= 1'b0;
    usb_fifo_rx_strobe <= 1'b0;
    latched_fifo_overflow <= fifo_overflow | latched_fifo_overflow;

    // Increment the millisecond timer
    if (milli_counter == 124999) begin
        milli_counter <= 0;
        timer <= timer + 1;
    end else
        milli_counter <= milli_counter + 1'b1;

    if (sdcard_cmd_ack || reset)
        sdcard_cmd <= 48'hFFFFFFFFFFFF;

    if (aux_hwregs_req && aux_hwregs_write) begin
        // Write to hardware registers
        case(aux_hwregs_addr)
            16'h0000: begin
                if (aux_hwregs_wdata[23:0] != seven_seg)
                    $display("[%t] 7SEG = %06X", $time, aux_hwregs_wdata[23:0]);
                if (aux_hwregs_strb[0]) seven_seg[7:0] <= aux_hwregs_wdata[7:0];
                if (aux_hwregs_strb[1]) seven_seg[15:8] <= aux_hwregs_wdata[15:8];
                if (aux_hwregs_strb[2]) seven_seg[23:16] <= aux_hwregs_wdata[23:16];
            end
            16'h0004: begin
                if (aux_hwregs_wdata[9:0] != LEDR)
                    $display("[%t] LED = %03X", $time, aux_hwregs_wdata[9:0]);
                if (aux_hwregs_strb[0])  LEDR[7:0] <= aux_hwregs_wdata[7:0];
                if (aux_hwregs_strb[1])  LEDR[9:8] <= aux_hwregs_wdata[9:8];
            end
            16'h0010: begin 
                // Writes to the UART TX are handled by the FIFO
                // synthesis translate_off
                $write("%c", aux_hwregs_wdata[7:0]);
                // synthesis translate_on
            end 
            16'h0028: begin
                if (aux_hwregs_strb[0])  timer[7:0] <= aux_hwregs_wdata[7:0];
                if (aux_hwregs_strb[1])  timer[15:8] <= aux_hwregs_wdata[15:8];
                if (aux_hwregs_strb[2])  timer[23:16] <= aux_hwregs_wdata[23:16];
                if (aux_hwregs_strb[3])  timer[31:24] <= aux_hwregs_wdata[31:24];
            end
            16'h002C: begin
                // I2C data out register
                i2c_data <= aux_hwregs_wdata[23:0];
                i2c_start <= 1'b1;
            end
            16'h0034: begin
                latched_fifo_overflow <= aux_hwregs_wdata[2:0];
            end
            16'h003C: begin
                vga_obj_list <= aux_hwregs_wdata[25:0];
            end
            16'h0040: begin
                vga_obj_num_fixed <= aux_hwregs_wdata[7:0];
            end
            16'h0044: begin
                sdcard_enable <= aux_hwregs_wdata[0];
                sdcard_clk_fast <= aux_hwregs_wdata[1];
            end
            16'h0048: begin
                if (aux_hwregs_strb[1]) sdcard_cmd[47:40] <= aux_hwregs_wdata[15:8];
                if (aux_hwregs_strb[0]) sdcard_cmd[39:32] <= aux_hwregs_wdata[7:0];
            end
            16'h004C: begin
                if (aux_hwregs_strb[3]) sdcard_cmd[31:24] <= aux_hwregs_wdata[31:24];
                if (aux_hwregs_strb[2]) sdcard_cmd[23:16] <= aux_hwregs_wdata[23:16];
                if (aux_hwregs_strb[1]) sdcard_cmd[15:8] <= aux_hwregs_wdata[15:8];
                if (aux_hwregs_strb[0]) sdcard_cmd[7:0] <= aux_hwregs_wdata[7:0];
            end
            16'h0054: begin
                copperlist_addr <= aux_hwregs_wdata[25:0];
            end
            16'h0058: begin
                blitter_cmd <= aux_hwregs_wdata;
                blitter_cmd_valid <= 1'b1;
            end
            16'h005C: begin
                usb_fifo_tx_strobe <= 1'b1;
                usb_fifo_tx_data <= aux_hwregs_wdata[8:0];
            end
            default: begin end
        endcase

    end else if (aux_hwregs_req && !aux_hwregs_write) begin
        // Read from hardware registers
        casez(aux_hwregs_addr)
            16'h0000: aux_hwregs_rdata <= {8'h00, seven_seg}; 
            16'h0004: aux_hwregs_rdata <= {22'b0, LEDR};
            16'h0008: aux_hwregs_rdata <= {22'b0, SW};
            16'h000C: aux_hwregs_rdata <= {28'b0, KEY};
            16'h0010: aux_hwregs_rdata <= {22'b0, fifo_tx_slots_free};
            16'h0014: begin
                aux_hwregs_rdata <= fifo_rx_not_empty ? {24'b0, fifo_rx_data} : 32'hffffffff;
            end
            16'h0018: aux_hwregs_rdata <= {22'b0, mouse_x};
            16'h001C: aux_hwregs_rdata <= {22'b0, mouse_y};
            16'h0020: aux_hwregs_rdata <= {29'b0, mouse_buttons};
            16'h0024: aux_hwregs_rdata <= key_read_valid ? {24'b0, key_read_data} : 32'hffffffff;
            16'h0028: aux_hwregs_rdata <= timer;
            16'h002C: aux_hwregs_rdata <= {30'b0, i2c_ack_error, i2c_busy};
            16'h0030: begin
                        aux_hwregs_rdata <= 32'h00000000; // SIMULATION register
                        // synthesis translate_off
                        aux_hwregs_rdata <= 32'h00000001;
                        // synthesis translate_on
                      end
            16'h0034: aux_hwregs_rdata <= {29'b0, latched_fifo_overflow};
            16'h0038: aux_hwregs_rdata <= {{22{ypos[9]}}, ypos};
            16'h003C: aux_hwregs_rdata <= {6'b0, vga_obj_list};
            16'h0040: aux_hwregs_rdata <= {24'b0, vga_obj_num_fixed};
            16'h0044: aux_hwregs_rdata <= {30'b0, sdcard_clk_fast, sdcard_enable};
            16'h0048: aux_hwregs_rdata <= sdcard_cmd[31:0];
            16'h004C: aux_hwregs_rdata <= {16'b0,sdcard_cmd[47:32]};
            16'h0050: begin 
                        aux_hwregs_rdata <= sdcard_rx_data;
                        sdcard_rx_data <= 32'hFFFFFFFF;
                      end
            16'h0054: aux_hwregs_rdata <= {6'b0, copperlist_addr};
            16'h0058: aux_hwregs_rdata <= {24'b0, blitter_free};
            16'h0060: begin
                aux_hwregs_rdata <= usb_fifo_rx_empty ? 32'hffffffff : {23'b0, usb_fifo_rx_data};
            end
            default:  aux_hwregs_rdata <= 32'b0;
        endcase
    end

    // latch the sdcard_rx_data
    if (sdcard_rx_valid)
        sdcard_rx_data <= {24'b0, sdcard_rx};

    if (reset) begin
        seven_seg <= 24'h000000;
        LEDR <= 10'b0;
        timer <= 0;
        latched_fifo_overflow <= 3'b0;
        sdcard_enable <= 1'b0;
        copperlist_addr <= 26'b0;
    end
end

always_ff @(posedge clock) begin
    // Capture the CPU PC when KEY0 is pressed
    if (KEY[1]==0 && prev_key0==1) begin
        // Key 0 pressed
        captured_pc <= cpu_pc[23:0];
    end
    prev_key0 <= KEY[1];
end


seven_seg  seven_seg_inst (
    .seven_seg_data(KEY[1] ? seven_seg : captured_pc[23:0]),
    .HEX0(HEX0),
    .HEX1(HEX1),
    .HEX2(HEX2),
    .HEX3(HEX3),
    .HEX4(HEX4),
    .HEX5(HEX5)
  );

uart  uart_inst (
    .clock(clock),
    .reset(reset),
    .UART_RX(UART_RX),
    .UART_TX(UART_TX),
    .rx_complete(uart_rx_complete),
    .rx_data(uart_rx_data),
    .tx_valid(fifo_tx_not_empty),
    .tx_data(fifo_tx_data),
    .tx_complete(fifo_tx_complete)
  );

wire tx_strobe = aux_hwregs_req && aux_hwregs_write && aux_hwregs_addr[15:0] == 16'h0010;

byte_fifo  uart_tx_fifo (
    .clk(clock),
    .reset(reset),
    .write_enable(tx_strobe),
    .write_data(aux_hwregs_wdata[7:0]),
    .read_enable(fifo_tx_complete),
    .read_data(fifo_tx_data),
    .slots_free(fifo_tx_slots_free),
    .not_empty(fifo_tx_not_empty),
    .overflow(fifo_overflow[0])
  );

wire rx_strobe = aux_hwregs_req && !aux_hwregs_write && aux_hwregs_addr[15:0] == 16'h0014;

byte_fifo  uart_rx_fifo (
    .clk(clock),
    .reset(reset),
    .write_enable(uart_rx_complete),
    .write_data(uart_rx_data),
    .read_enable(rx_strobe),
    .read_data(fifo_rx_data),
    .slots_free(),
    .not_empty(fifo_rx_not_empty),
    .overflow(fifo_overflow[1])
  );

mouse_interface  mouse_interface_inst (
    .clock(clock),
    .reset(reset),
    .PS2_CLK(PS2_CLK),
    .PS2_DAT(PS2_DAT),
    .mouse_x(mouse_x),
    .mouse_y(mouse_y),
    .mouse_buttons(mouse_buttons)
  );  

keyboard_if  keyboard_if_inst (
    .clock(clock),
    .reset(reset),
    .PS2_CLK2(PS2_CLK2),
    .PS2_DAT2(PS2_DAT2),
    .keyboard_code(keyboard_code),
    .keyboard_strobe(keyboard_strobe)
  );

wire key_read_strobe = aux_hwregs_req && !aux_hwregs_write && aux_hwregs_addr[15:0] == 16'h0024;

byte_fifo  keyboard_rx_fifo (
    .clk(clock),
    .reset(reset),
    .write_enable(keyboard_strobe),
    .write_data(keyboard_code),
    .read_enable(key_read_strobe),
    .read_data(key_read_data),
    .slots_free(),
    .not_empty(key_read_valid),
    .overflow(fifo_overflow[2])
  );

i2c_master  i2c_master_inst (
    .clock(clock),
    .reset(reset),
    .SDA(SDA),
    .SCL(SCL),
    .start(i2c_start),
    .data_in(i2c_data),
    .busy(i2c_busy),
    .ack_error(i2c_ack_error)
  );


spi_master  spi_master_inst (
    .clock(clock),
    .reset(reset),
    .sdcard_enable(sdcard_enable),
    .sdcard_clk_fast(sdcard_clk_fast),
    .sdcard_cmd(sdcard_cmd),
    .sdcard_cmd_ack(sdcard_cmd_ack),
    .sdcard_rx_valid(sdcard_rx_valid),
    .sdcard_rx(sdcard_rx),
    .SD_CS(SD_CS),
    .SD_SCLK(SD_SCLK),
    .SD_MOSI(SD_MOSI),
    .SD_MISO(SD_MISO)
  );

async_fifo usb_tx_fifo (
    .wr_clk(clock),
    .rd_clk(usb_clock),
    .rst_n(!reset),
    .wr_en(usb_fifo_tx_strobe),
    .din(usb_fifo_tx_data),
    .full(),
    .rd_en(usb_tx_strobe),
    .dout(usb_tx_data),
    .empty(usb_tx_empty)
  );

async_fifo usb_rx_fifo (
    .wr_clk(usb_clock),
    .rd_clk(clock),
    .rst_n(!reset),
    .wr_en(usb_rx_strobe),
    .din(usb_rx_data),
    .full(),
    .rd_en(usb_fifo_rx_strobe),
    .dout(usb_fifo_rx_data),
    .empty(usb_fifo_rx_empty)
  );

usb_phy  usb_phy_inst (
    .clock(usb_clock),
    .reset(reset),
    .usb_out_p(usb_out_p),
    .usb_out_n(usb_out_n),
    .usb_out_en(usb_out_en),
    .usb_in_p(usb_in_p),
    .usb_in_n(usb_in_n),
    .usb_tx_strobe(usb_tx_strobe),
    .usb_tx_valid(!usb_tx_empty),
    .usb_tx_data(usb_tx_data),
    .usb_rx_strobe(usb_rx_strobe),
    .usb_rx_data(usb_rx_data)
  );

wire unused = &{cpu_pc[31:24]};

endmodule
