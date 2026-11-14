`timescale 1ns / 1ps

// Blitter read memory module
//

module blitter_readmem (
    input  logic        clock,
    input  logic        reset,

    // Input from address generator
    input  logic         ag_valid,
    output logic         ag_ready,
    input  logic [3:0]   ag_mode,
    input  logic [25:0]  ag_dest_addr,
    input  logic [25:0]  ag_src_addr,

    // Output 
    output logic         rm_valid,
    output logic         rm_ready,
    output logic [3:0]   rm_mode,
    output logic [25:0]  rm_addr,
    output logic [7:0]   rm_rdata,

    // Interface to memory
    output logic        br_sdram_req,
    input  logic        br_sdram_ack,
    output logic [25:0] br_sdram_addr,
    output logic [4:0]  br_sdram_tag,
    input  logic [1:0]  br_sdram_rvalid,
    input  logic [31:0] br_sdram_rdata,
    input  logic [4:0]  br_sdram_rtag
);

// ===================================================================
//          Latch input signals from address generator
// ===================================================================

logic         this_valid;
logic [3:0]   this_mode;
logic [25:0]  this_dest_addr;
logic [25:0]  this_src_addr;


assign ag_ready = 1'b1; // For now - always ready

always_ff @(posedge clock) begin
    if (ag_ready) begin
        this_valid     <= ag_valid;
        this_mode      <= ag_mode;
        this_dest_addr <= ag_dest_addr;
        this_src_addr  <= ag_src_addr;
    end
end

// =================================================================
//                   Transaction queue
// =================================================================
// Maintain a queue of in-flight transactions. 

logic        fifo_write_enable;
logic        fifo_nearly_full;
logic [59:0] fifo_write_data;
logic        fifo_read_enable;
logic        fifo_read_valid;
logic [59:0] fifo_read_data;

word_fifo  word_fifo_inst (
    .clock(clock),
    .reset(reset),
    .write_enable(fifo_write_enable),
    .fifo_nearly_full(fifo_nearly_full),
    .write_data(fifo_write_data),
    .read_enable(fifo_read_enable),
    .read_valid(fifo_read_valid),
    .read_data(fifo_read_data)
  );


// ===================================================================
//        Check if the address matches the current one
// ===================================================================

logic [25:0]  current_addr, next_current_addr;
logic [7:0]   

always_comb begin
    if ()

always_ff @(posedge clock) begin
    current_addr <= next_current_addr;
end




endmodule
