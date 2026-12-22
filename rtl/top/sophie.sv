`timescale 1ns/1ns

// Top level module for the SOPHIE (System Organision and Peripheral Hardware IntEgration) 

module sophie (
    input logic         clock,
    input logic         reset,

    // CPU bus
    input  logic        cpu_aux_req,        // Request to read/write the data memory
    input  logic        cpu_aux_write,      // Indicates a write operation to the data memory
    input  logic [31:0] cpu_aux_addr,       // Address for the read/write
    input  logic [31:0] cpu_aux_wdata,      // Data to be written to the data memory
    input  logic [3:0]  cpu_aux_strb,       // Byte enable signals (For both read and write)
    input  logic [4:0]  cpu_aux_dest,       // Destination register for a load
    output logic        cpu_aux_rvalid,     // Indicates that the data read from the data memory is valid
    output logic [31:0] cpu_aux_rdata,      // Data read from the data memory
    output logic [4:0]  cpu_aux_rdest,      // Destination register for the instruction in stage 3

    // Instruction memory
    output logic        aux_irom_req,        // Request to read/write the instruction memory
    output logic        aux_irom_write,      // Indicates a write operation to the instruction memory
    output logic [15:0] aux_irom_addr,       // Address for the read/write operation
    output logic [31:0] aux_irom_wdata,      // Data to be written to the instruction memory
    input  logic [31:0] aux_irom_rdata,      // Data read from the instruction memory

    // Iris bus  (write only)
    output logic        aux_iris_req,        // Request to read/write the Iris memory
    output logic [15:0] aux_iris_addr,       // Address for the read/write operation
    output logic [31:0] aux_iris_wdata,      // Data to be written to the Iris memory
    input  logic [9:0]  ypos,                // Current Y position of the rasterizer
    input  logic [10:0] xpos,                // Current X position of the rasterizer
    input  logic        start_of_frame,
    output logic [25:0] vga_obj_list,
    output logic [7:0]  vga_obj_num_fixed,

    // Gemma bus (read/write)
    output logic        aux_gemma_req,       // Request to read/write the Gemma memory
    output logic        aux_gemma_write,     // Indicates a write operation to the Gemma memory
    output logic [15:0] aux_gemma_addr,      // Address for the read/write operation
    output logic [31:0] aux_gemma_wdata,     // Data to be written to the Gemma memory
    input  logic [31:0] aux_gemma_rdata,     // Data read from the Gemma memory

    output logic [31:0] blitter_cmd,
    output logic        blitter_cmd_valid,
    input  logic [9:0]  blitter_free,

    // Chip pins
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

    output logic        SD_CS,
    output logic        SD_SCLK,
    output logic        SD_MOSI,
    input  logic        SD_MISO,

    // USB interface
    input  logic      usb_clock,
    output logic      usb_out_p,       // USB D+ line
    output logic      usb_out_n,       // USB D- line
    output logic      usb_out_en,      // USB output enable
    input logic       usb_in_p,        // USB D+ line input
    input logic       usb_in_n,        // USB D- line input

    // Audio codec
    output logic        AUD_XCK,
    output logic        AUD_BCLK,
    output logic        AUD_DACLRCK,
    output logic        AUD_DACDAT,

    // SDRAM read interface (from arbiter)
    output logic        sophie_sdram_req,
    input  logic        sophie_sdram_ack,
    output logic [25:0] sophie_sdram_addr,
    output logic [7:0]  sophie_sdram_tag,
    input  logic [1:0]  sophie_sdram_rvalid,
    input  logic [31:0] sophie_sdram_rdata,
    input  logic [7:0]  sophie_sdram_rtag,

    output logic [9:0]  mouse_x,
    output logic [9:0]  mouse_y,
    input  logic [31:0] cpu_pc             // Current CPU PC (for capture on seven seg)
);

logic        aux_hwregs_req;
logic        aux_hwregs_write;
logic [15:0] aux_hwregs_addr;
logic [31:0] aux_hwregs_wdata;
logic [3:0]  aux_hwregs_strb;
logic [31:0] aux_hwregs_rdata;
logic [31:0] audio_hwregs_rdata;
logic [31:0] combined_hwregs_rdata;

// SDRAM arbiter internal signals
logic         audio_sdram_req;
logic         audio_sdram_ack;
logic [25:0]  audio_sdram_addr;
logic [1:0]   audio_sdram_rvalid;
logic [31:0]  audio_sdram_rdata;

// Copper SDRAM interface
logic         copper_sdram_req;
logic         copper_sdram_ack;
logic [25:0]  copper_sdram_addr;
logic [1:0]   copper_sdram_rvalid;
logic [31:0]  copper_sdram_rdata;

// Copper auxiliary interface signals
logic         copper_aux_req;
logic         copper_aux_ack;
logic [19:0]  copper_aux_addr;
logic [31:0]  copper_aux_wdata;

assign combined_hwregs_rdata = aux_hwregs_rdata | audio_hwregs_rdata;

// ================================================================
//                  ADDRESS DECODER
// ================================================================

sophie_address_decoder  sophie_address_decoder_inst (
    .clock(clock),
    .reset(reset),
    .cpu_aux_req(cpu_aux_req),
    .cpu_aux_write(cpu_aux_write),
    .cpu_aux_addr(cpu_aux_addr),
    .cpu_aux_wdata(cpu_aux_wdata),
    .cpu_aux_strb(cpu_aux_strb),
    .cpu_aux_dest(cpu_aux_dest),
    .cpu_aux_rvalid(cpu_aux_rvalid),
    .cpu_aux_rdata(cpu_aux_rdata),
    .cpu_aux_rdest(cpu_aux_rdest),
    .copper_aux_req(copper_aux_req),
    .copper_aux_ack(copper_aux_ack),
    .copper_aux_addr(copper_aux_addr),
    .copper_aux_wdata(copper_aux_wdata),
    .aux_hwregs_req(aux_hwregs_req),
    .aux_hwregs_write(aux_hwregs_write),
    .aux_hwregs_addr(aux_hwregs_addr),
    .aux_hwregs_wdata(aux_hwregs_wdata),
    .aux_hwregs_strb(aux_hwregs_strb),
    .aux_hwregs_rdata(combined_hwregs_rdata),
    .aux_irom_req(aux_irom_req),
    .aux_irom_write(aux_irom_write),
    .aux_irom_addr(aux_irom_addr),
    .aux_irom_wdata(aux_irom_wdata),
    .aux_irom_rdata(aux_irom_rdata),
    .aux_gemma_req(aux_gemma_req),
    .aux_gemma_write(aux_gemma_write),
    .aux_gemma_addr(aux_gemma_addr),
    .aux_gemma_wdata(aux_gemma_wdata),
    .aux_gemma_rdata(aux_gemma_rdata),
    .aux_iris_req(aux_iris_req),
    .aux_iris_addr(aux_iris_addr),
    .aux_iris_wdata(aux_iris_wdata)
  );

// ================================================================
//                  AUDIO interface
// ================================================================

audio audio_inst (
    .clock(clock),
    .reset(reset),
    .hwregs_request(aux_hwregs_req),
    .hwregs_write(aux_hwregs_write),
    .hwregs_addr(aux_hwregs_addr),
    .hwregs_wdata(aux_hwregs_wdata),
    .hwregs_rdata(audio_hwregs_rdata),
    .AUD_XCK(AUD_XCK),
    .AUD_BCLK(AUD_BCLK),
    .AUD_DACLRCK(AUD_DACLRCK),
    .AUD_DACDAT(AUD_DACDAT),
    .sdram_request(audio_sdram_req),
    .sdram_ack(audio_sdram_ack),
    .sdram_address(audio_sdram_addr),
    .sdram_rvalid(audio_sdram_rvalid),
    .sdram_rdata(audio_sdram_rdata)
  );

// ================================================================
//                  SDRAM ARBITER
// ================================================================

sophie_sdram_arb  sophie_sdram_arb_inst (
    .clock(clock),
    .reset(reset),
    .audio_sdram_req(audio_sdram_req),
    .audio_sdram_ack(audio_sdram_ack),
    .audio_sdram_addr(audio_sdram_addr),
    .sophie_sdram_req(sophie_sdram_req),
    .sophie_sdram_ack(sophie_sdram_ack),
    .sophie_sdram_addr(sophie_sdram_addr),
    .sophie_sdram_tag(sophie_sdram_tag),
    .sophie_sdram_rvalid(sophie_sdram_rvalid),
    .sophie_sdram_rtag(sophie_sdram_rtag),
    .sophie_sdram_rdata(sophie_sdram_rdata),
    .audio_sdram_rdata(audio_sdram_rdata),
    .audio_sdram_rvalid(audio_sdram_rvalid),
    .copper_sdram_req(copper_sdram_req),
    .copper_sdram_ack(copper_sdram_ack),
    .copper_sdram_addr(copper_sdram_addr),
    .copper_sdram_rvalid(copper_sdram_rvalid),
    .copper_sdram_rdata(copper_sdram_rdata)
  );

// ================================================================
//                  HWREGS interface
// ================================================================

logic [25:0] copperlist_addr;

sophie_hwregs  sophie_hwregs_inst (
    .clock(clock),
    .reset(reset),
    .aux_hwregs_req(aux_hwregs_req),
    .aux_hwregs_write(aux_hwregs_write),
    .aux_hwregs_addr(aux_hwregs_addr),
    .aux_hwregs_strb(aux_hwregs_strb),
    .aux_hwregs_wdata(aux_hwregs_wdata),
    .aux_hwregs_rdata(aux_hwregs_rdata),
    .ypos(ypos),
    .HEX0(HEX0),
    .HEX1(HEX1),
    .HEX2(HEX2),
    .HEX3(HEX3),
    .HEX4(HEX4),
    .HEX5(HEX5),
    .KEY(KEY),
    .LEDR(LEDR),
    .SW(SW),
    .UART_TX(UART_TX),
    .UART_RX(UART_RX),
    .PS2_CLK(PS2_CLK),
    .PS2_DAT(PS2_DAT),
    .PS2_CLK2(PS2_CLK2),
    .PS2_DAT2(PS2_DAT2),
    .SDA(SDA),
    .SCL(SCL),
    .SD_CS(SD_CS),
    .SD_SCLK(SD_SCLK),
    .SD_MOSI(SD_MOSI),
    .SD_MISO(SD_MISO),
    .blitter_cmd(blitter_cmd),
    .blitter_cmd_valid(blitter_cmd_valid),
    .blitter_free(blitter_free),
    .mouse_x(mouse_x),
    .mouse_y(mouse_y),
    .cpu_pc(cpu_pc),
    .copperlist_addr(copperlist_addr),
    .vga_obj_list(vga_obj_list),
    .vga_obj_num_fixed(vga_obj_num_fixed),
    .usb_out_p(usb_out_p),
    .usb_out_n(usb_out_n),
    .usb_out_en(usb_out_en),
    .usb_in_p(usb_in_p),
    .usb_in_n(usb_in_n),
    .usb_clock(usb_clock)
  );

// ================================================================
//                  COPPER
// ================================================================

copper  copper_inst (
    .clock(clock),
    .reset(reset),
    .copper_aux_req(copper_aux_req),
    .copper_aux_ack(copper_aux_ack),
    .copper_aux_addr(copper_aux_addr),
    .copper_aux_wdata(copper_aux_wdata),
    .ypos(ypos),
    .xpos(xpos),
    .start_of_frame(start_of_frame),
    .copperlist_addr(copperlist_addr),
    .copper_sdram_req(copper_sdram_req),
    .copper_sdram_ack(copper_sdram_ack),
    .copper_sdram_addr(copper_sdram_addr),
    .copper_sdram_rvalid(copper_sdram_rvalid),
    .copper_sdram_rdata(copper_sdram_rdata)
  );


endmodule
